(* Validation.wlt - APIRouterValidate[routes] and the 500 fallback router *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];
Get[FileNameJoin[{DirectoryName[$InputFileName], "HTTPTestHelpers.wl"}]];

ok[_] := HTTPResponse["ok"]

(* {tag, path, method} of each Failure, method Missing when not relevant *)
failureSummary[failures_List] :=
  {First[#], #["Path"], Lookup[Last[#], "Method", Missing[]]} & /@ failures

(* -- Valid table --------------------------------------------------------------- *)

VerificationTest[
  APIRouterValidate[{
    "/"                   -> <|"GET" -> (ok[#] &)|>,
    "/users"              -> <|"GET" -> ok, "POST" -> APIOperation[<||>, ok[#] &]|>,
    "/users/{id:Integer}" -> <|"GET" -> (ok[#] &), "DELETE" -> (ok[#] &)|>,
    "/users/{id}/posts"   -> <|"GET" -> APIOperation[
      <|"Query"       -> <|"page" -> Restricted["Integer", {1, 100}] -> 1|>,
        "Body"        -> <|"title" -> "String"|>,
        "Status"      -> 201,
        "Summary"     -> "List posts",
        "Description" -> "Posts by one user",
        "Tags"        -> {"posts"},
        "OperationId" -> "listPosts",
        "Path"        -> <|"id" -> "User id"|>,
        "Responses"   -> <|200 -> <|"title" -> "String"|>|>|>,
      ok[#] &]|>,
    "/users/me"           -> <|"GET" -> (ok[#] &)|>
  }],
  {},
  TestID -> "Validation-valid-table-has-no-failures"
]

(* -- Cross-route conflicts ------------------------------------------------------ *)

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users"        -> <|"GET" -> ok|>,
    "/users/{id}"   -> <|"GET" -> ok|>,
    "/users"        -> <|"POST" -> ok|>,
    "/users/{id:String}" -> <|"PUT" -> ok|>
  }],
  {{"duplicatePath", "/users", Missing[]},
   {"duplicatePath", "/users/{id:String}", Missing[]}},
  TestID -> "Validation-duplicate-paths"
]

VerificationTest[
  Module[{failures = APIRouterValidate[{
      "/users/{id}"            -> <|"GET" -> ok|>,
      "/users/{userId}/posts"  -> <|"GET" -> ok|>,
      "/users/{id}/comments"   -> <|"GET" -> ok|>,
      "/users/me"              -> <|"GET" -> ok|>,
      "/posts/{slug}"          -> <|"GET" -> ok|>}]},
    {failureSummary[failures], #["ConflictsWith"] & /@ failures}],
  {{{"ambiguousDynamic", "/users/{userId}/posts", Missing[]}}, {"/users/{id}"}},
  TestID -> "Validation-sibling-paths-with-different-dynamic-names"
]

VerificationTest[
  Module[{failures = APIRouterValidate[{
      "/x/{id:Integer}"  -> <|"GET" -> ok|>,
      "/x/{id}"          -> <|"GET" -> ok|>,
      "/y/{id:String}/a" -> <|"GET" -> ok|>,
      "/y/{id}/b"        -> <|"GET" -> ok|>}]},
    {failureSummary[failures], #["ConflictsWith"] & /@ failures}],
  {{{"ambiguousDynamic", "/x/{id}", Missing[]}}, {"/x/{id:Integer}"}},
  TestID -> "Validation-sibling-paths-with-same-name-different-types"
]

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users" -> {
      ""            -> <|"GET" -> ok|>,
      "/{id}"       -> <|"GET" -> ok|>,
      "/{userId}/x" -> <|"GET" -> ok|>},
    "/users" -> <|"POST" -> ok|>
  }],
  {{"duplicatePath", "/users", Missing[]},
   {"ambiguousDynamic", "/users/{userId}/x", Missing[]}},
  TestID -> "Validation-checks-apply-to-nested-routes"
]

(* -- Malformed table entries --------------------------------------------------- *)

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users" -> <|"GET" -> ok|>,
    "/posts" -> "not handlers",
    "/nested" -> {42}
  }],
  {{"invalidRoute", "/posts", Missing[]}, {"invalidRoute", "/nested", Missing[]}},
  TestID -> "Validation-entry-not-a-route-rule"
]

(* -- Path types ---------------------------------------------------------------- *)

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users/{id:Int}"  -> <|"GET" -> ok|>,
    "/posts/{slug}"    -> <|"GET" -> ok|>
  }],
  {{"invalidType", "/users/{id:Int}", Missing[]}},
  TestID -> "Validation-unknown-path-type"
]

(* -- Methods and handlers ------------------------------------------------------ *)

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users" -> <|"GET" -> ok, "FETCH" -> ok, "post" -> ok|>
  }],
  {{"unknownMethod", "/users", "FETCH"}, {"unknownMethod", "/users", "post"}},
  TestID -> "Validation-unknown-http-method"
]

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users" -> <|"GET" -> "not a handler", "POST" -> 42,
                  "PUT" -> APIOperation[<||>, "not a handler"], "DELETE" -> ok|>
  }],
  {{"invalidHandler", "/users", "GET"}, {"invalidHandler", "/users", "POST"},
   {"invalidHandler", "/users", "PUT"}},
  TestID -> "Validation-handler-not-function-symbol-or-operation"
]

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/users" -> <|"GET" -> Null, "POST" -> None, "PUT" -> True,
                  "PATCH" -> APIOperation[<||>, Null], "DELETE" -> ok|>
  }],
  {{"invalidHandler", "/users", "GET"}, {"invalidHandler", "/users", "POST"},
   {"invalidHandler", "/users", "PUT"}, {"invalidHandler", "/users", "PATCH"}},
  TestID -> "Validation-handler-system-symbol-rejected"
]

(* -- APIOperation specs -------------------------------------------------------- *)

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/a" -> <|"GET"    -> APIOperation[{"Query" -> <||>}, ok],
              "POST"   -> APIOperation[<|"Bdoy" -> <||>|>, ok],
              "PUT"    -> APIOperation[<|"Query" -> {"page" -> "Integer"}|>, ok],
              "PATCH"  -> APIOperation[<|"Query" -> <|"Body" -> "String"|>|>, ok],
              "DELETE" -> APIOperation[<|"Status" -> "201"|>, ok]|>,
    "/b" -> <|"POST"   -> APIOperation[<|"Status" -> 999|>, ok]|>
  }],
  {{"invalidOperationSpec", "/a", "GET"},
   {"unknownOperationKey",  "/a", "POST"},
   {"invalidQuerySpec",     "/a", "PUT"},
   {"reservedParamName",    "/a", "PATCH"},
   {"invalidStatus",        "/a", "DELETE"},
   {"invalidStatus",        "/b", "POST"}},
  TestID -> "Validation-malformed-APIOperation-specs"
]

VerificationTest[
  failureSummary @ APIRouterValidate[{
    "/q" -> <|
      "GET"    -> APIOperation[<|"Query" -> <|"a" -> Restricted["Foo"]|>|>, ok],
      "POST"   -> APIOperation[<|"Query" -> <|"a" -> "Integr"|>|>, ok],
      "PUT"    -> APIOperation[<|"Query" -> <|"a" -> 42 -> 1|>|>, ok],
      "PATCH"  -> APIOperation[<|"Query" -> <|"a" -> <|"Interpreter" -> "Nope"|>|>|>, ok],
      "DELETE" -> APIOperation[<|"Query" -> <|"a" -> <|"Required" -> "no"|>|>|>, ok]|>,
    "/b" -> <|
      "GET"    -> APIOperation[<|"Body" -> 17|>, ok],
      "POST"   -> APIOperation[<|"Body" -> <|"name" -> "Strng"|>|>, ok],
      "PUT"    -> APIOperation[<|"Body" -> RepeatingElement["Foo"]|>, ok]|>,
    "/r" -> <|
      "GET"    -> APIOperation[<|"Responses" -> {200 -> Null}|>, ok],
      "POST"   -> APIOperation[<|"Responses" -> <|"200" -> Null|>|>, ok],
      "PUT"    -> APIOperation[<|"Responses" -> <|200 -> 17|>|>, ok],
      "PATCH"  -> APIOperation[<|"Responses" -> <|1000 -> Null|>|>, ok]|>
  }],
  {{"invalidQueryParamSpec", "/q", "GET"},
   {"invalidQueryParamSpec", "/q", "POST"},
   {"invalidQueryParamSpec", "/q", "PUT"},
   {"invalidQueryParamSpec", "/q", "PATCH"},
   {"invalidQueryParamSpec", "/q", "DELETE"},
   {"invalidBodySpec",       "/b", "GET"},
   {"invalidBodySpec",       "/b", "POST"},
   {"invalidBodySpec",       "/b", "PUT"},
   {"invalidResponsesSpec",  "/r", "GET"},
   {"invalidResponsesSpec",  "/r", "POST"},
   {"invalidResponsesSpec",  "/r", "PUT"},
   {"invalidResponsesSpec",  "/r", "PATCH"}},
  TestID -> "Validation-malformed-query-body-responses-specs"
]

VerificationTest[
  APIRouterValidate[{
    "/ok" -> <|"GET" -> APIOperation[
      <|"Query" -> <|
          "a" -> "Integer",
          "b" -> "Date",
          "c" -> Restricted["String", {{"x", "y"}}] -> "x",
          "d" -> <|"Interpreter" -> "Number", "Required" -> False, "Help" -> "d"|>|>,
        "Body" -> CompoundElement[<|
          "tags" -> RepeatingElement["String"],
          "addr" -> CompoundElement[<|"city" -> "String"|>]|>],
        "Responses" -> <|200 -> <|"id" -> "Integer"|>, 204 -> Null, 404 -> None|>|>,
      ok]|>
  }],
  {},
  TestID -> "Validation-documented-spec-forms-accepted"
]

(* -- APIRouter on an invalid table: 500 fallback router ------------------------- *)

invalidTable = {
  "/users"        -> <|"GET" -> ok|>,
  "/users"        -> <|"POST" -> ok|>,
  "/users/{id:X}" -> <|"FETCH" -> ok|>
};

VerificationTest[
  Quiet[APIRouter[invalidTable]];
  Module[{router = Quiet[APIRouter[invalidTable]]},
    {#["StatusCode"], #["ContentType"], #["Body"]} & /@ {
      APIRouterTests`sendRequest[router,
        HTTPRequest["http://localhost/users", <|"Method" -> "GET"|>]],
      APIRouterTests`sendRequest[router,
        HTTPRequest["http://localhost/anything/else", <|"Method" -> "DELETE"|>]],
      APIRouterTests`sendRequest[router,
        HTTPRequest["http://localhost/", <|"Method" -> "POST"|>]]}],
  ConstantArray[
    {500, "application/json", <|"error" -> "Internal Server Error"|>}, 3],
  TestID -> "Validation-invalid-table-router-answers-500-everywhere"
]

VerificationTest[
  Head[APIRouter[invalidTable]],
  URLDispatcher,
  {APIRouter::duplicatePath, APIRouter::invalidType, APIRouter::unknownMethod,
   APIRouter::invalidRouter},
  TestID -> "Validation-invalid-table-issues-messages-returns-URLDispatcher"
]

VerificationTest[
  Head[Quiet[APIRouter[{"/a" -> <|"GET" -> ok|>, 42, "/b" :> <|"GET" -> ok|>}]]],
  URLDispatcher,
  TestID -> "Validation-malformed-table-no-uncaught-throw"
]

(* A route table item that Throws while APIRouter builds the router: its InputForm,
   taken to describe the invalid item, Throws. Tagged and untagged Throws are both
   caught, reported with a message, and answered by the 500 fallback router. *)
taggedThrower /: InputForm[taggedThrower] := Throw["boom", "someTag"];
untaggedThrower /: InputForm[untaggedThrower] := Throw["boom"];

VerificationTest[
  APIRouterTests`sendRequest[APIRouter[{taggedThrower}],
    HTTPRequest["http://localhost/", <|"Method" -> "GET"|>]]["StatusCode"],
  500,
  {APIRouter::uncaughtThrow},
  TestID -> "Validation-tagged-foreign-throw-reported-and-falls-back-to-500"
]

VerificationTest[
  APIRouterTests`sendRequest[APIRouter[{untaggedThrower}],
    HTTPRequest["http://localhost/", <|"Method" -> "GET"|>]]["StatusCode"],
  500,
  {APIRouter::uncaughtThrow},
  TestID -> "Validation-untagged-foreign-throw-reported-and-falls-back-to-500"
]

VerificationTest[
  APIRouterTests`sendRequest[
    APIRouter[{"/users" -> <|"GET" -> (HTTPResponse["ok"] &)|>}],
    HTTPRequest["http://localhost/users", <|"Method" -> "GET"|>]]["StatusCode"],
  200,
  TestID -> "Validation-valid-table-router-serves-routes"
]
