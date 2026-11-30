(* SimpleAPI.wlt - tests for the SimpleAPI example project paclet.

   The routes are tested end to end in a plain kernel: each request goes through
   SimpleAPI`$Router with GenerateHTTPResponse (via sendRequest from the APIRouter
   test helpers), the same router WWE serves. *)

(* TestReport sets $TestFileName to this file; $InputFileName is the runner script. *)
$simpleAPIRoot = FileNameDrop[$TestFileName, -2];
$apiRouterRoot = FileNameDrop[$simpleAPIRoot, -3];

PacletDirectoryLoad[{$apiRouterRoot, $simpleAPIRoot}];
Needs["SimpleAPI`"];
Get[FileNameJoin[{$apiRouterRoot, "Tests", "HTTPTestHelpers.wl"}]];

send[method_String, path_String, body_String : ""] :=
  APIRouterTests`sendRequest[SimpleAPI`$Router,
    HTTPRequest["http://localhost" <> path, <|"Method" -> method, "Body" -> body|>]]

statusAndBody[resp_Association] := Lookup[resp, {"StatusCode", "Body"}]

(* -- Route table ---------------------------------------------------------------- *)

VerificationTest[
  APIRouterValidate[SimpleAPI`$Routes],
  {},
  TestID -> "SimpleAPI-route-table-is-valid"
]

VerificationTest[
  Head[SimpleAPI`$Router],
  URLDispatcher,
  TestID -> "SimpleAPI-router-is-a-URLDispatcher"
]

(* -- /users ---------------------------------------------------------------------- *)

VerificationTest[
  statusAndBody[send["GET", "/users"]],
  {200, <|"page" -> 1, "limit" -> 20,
    "users" -> {<|"id" -> 1, "name" -> "Alice", "email" -> "alice@example.com"|>,
                <|"id" -> 2, "name" -> "Bob", "email" -> "bob@example.com"|>}|>},
  TestID -> "SimpleAPI-list-users-uses-query-defaults"
]

VerificationTest[
  statusAndBody[send["GET", "/users?page=2&limit=1"]],
  {200, <|"page" -> 2, "limit" -> 1,
    "users" -> {<|"id" -> 2, "name" -> "Bob", "email" -> "bob@example.com"|>}|>},
  TestID -> "SimpleAPI-list-users-coerces-query-params"
]

VerificationTest[
  With[{resp = send["GET", "/users?limit=500"]},
    {resp["StatusCode"], #["source"] & /@ resp["Body", "errors"],
      #["param"] & /@ resp["Body", "errors"]}],
  {422, {"query"}, {"limit"}},
  TestID -> "SimpleAPI-list-users-rejects-out-of-range-limit"
]

VerificationTest[
  statusAndBody[send["POST", "/users", "{\"name\": \"Carol\", \"email\": \"carol@example.com\"}"]],
  {201, <|"id" -> 3, "name" -> "Carol", "email" -> "carol@example.com"|>},
  TestID -> "SimpleAPI-create-user-returns-201"
]

VerificationTest[
  With[{resp = send["POST", "/users", "{\"name\": \"Carol\", \"email\": \"not-an-email\"}"]},
    {resp["StatusCode"], #["param"] & /@ resp["Body", "errors"]}],
  {422, {"email"}},
  TestID -> "SimpleAPI-create-user-rejects-invalid-email"
]

VerificationTest[
  send["POST", "/users", "{not json"]["StatusCode"],
  400,
  TestID -> "SimpleAPI-create-user-rejects-unparsable-body"
]

(* -- /users/{id:Integer} --------------------------------------------------------- *)

VerificationTest[
  statusAndBody[send["GET", "/users/2"]],
  {200, <|"id" -> 2, "name" -> "Bob", "email" -> "bob@example.com"|>},
  TestID -> "SimpleAPI-get-user-by-integer-id"
]

VerificationTest[
  statusAndBody[send["GET", "/users/99"]],
  {404, <|"error" -> "User 99 not found"|>},
  TestID -> "SimpleAPI-get-unknown-user-returns-404"
]

VerificationTest[
  statusAndBody[send["PUT", "/users/1", "{\"name\": \"Alicia\"}"]],
  {200, <|"id" -> 1, "name" -> "Alicia", "email" -> "alice@example.com"|>},
  TestID -> "SimpleAPI-update-user-merges-body"
]

VerificationTest[
  statusAndBody[send["DELETE", "/users/1"]],
  {204, ""},
  TestID -> "SimpleAPI-delete-user-returns-204"
]

VerificationTest[
  With[{resp = send["PATCH", "/users/1"]},
    {resp["StatusCode"], resp["Headers", "allow"]}],
  {405, "GET, PUT, DELETE"},
  TestID -> "SimpleAPI-unhandled-method-returns-405-with-allow"
]

(* -- /openapi.json --------------------------------------------------------------- *)

VerificationTest[
  With[{doc = send["GET", "/openapi.json"]["Body"]},
    {doc["openapi"], doc["info", "title"], Sort[Keys[doc["paths"]]]}],
  {"3.1.0", "SimpleAPI", {"/openapi.json", "/users", "/users/{id}"}},
  TestID -> "SimpleAPI-serves-openapi-document"
]
