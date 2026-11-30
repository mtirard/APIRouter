(* Router.wlt - APIRouter[routes] end-to-end through GenerateHTTPResponse *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];
Get[FileNameJoin[{DirectoryName[$InputFileName], "HTTPTestHelpers.wl"}]];

jsonResponse[expr_] :=
  HTTPResponse[ExportString[expr, "RawJSON"], <|"ContentType" -> "application/json"|>]

(* -- Literal route ------------------------------------------------------------- *)

VerificationTest[
  KeyTake[
    APIRouterTests`sendRequest[
      APIRouter[{"/users" -> <|"GET" -> (jsonResponse[{"ada", "bob"}] &)|>}],
      HTTPRequest["http://localhost/users", <|"Method" -> "GET"|>]],
    {"StatusCode", "Body"}
  ],
  <|"StatusCode" -> 200, "Body" -> {"ada", "bob"}|>,
  TestID -> "Router-literal-route-returns-handler-response"
]

(* -- Typed path parameter ------------------------------------------------------ *)

typedRouter = APIRouter[{
  "/users/{id:Integer}" ->
    <|"GET" -> (jsonResponse[<|"id" -> #id, "isInteger" -> IntegerQ[#id]|>] &)|>
}];

VerificationTest[
  KeyTake[
    APIRouterTests`sendRequest[typedRouter,
      HTTPRequest["http://localhost/users/42", <|"Method" -> "GET"|>]],
    {"StatusCode", "Body"}
  ],
  <|"StatusCode" -> 200, "Body" -> <|"id" -> 42, "isInteger" -> True|>|>,
  TestID -> "Router-integer-param-arrives-coerced"
]

VerificationTest[
  APIRouterTests`sendRequest[typedRouter,
    HTTPRequest["http://localhost/users/abc", <|"Method" -> "GET"|>]]["StatusCode"],
  404,
  TestID -> "Router-integer-param-rejects-non-digits"
]

typesRouter = APIRouter[{
  "/t/{n:Number}/{b:Boolean}/{u:UUID}/{s}" -> <|"GET" -> (jsonResponse[#] &)|>
}];

VerificationTest[
  APIRouterTests`sendRequest[typesRouter,
    HTTPRequest["http://localhost/t/-1.5/true/123e4567-e89b-12d3-a456-426614174000/x",
      <|"Method" -> "GET"|>]]["Body"],
  <|"n" -> -1.5, "b" -> True, "u" -> "123e4567-e89b-12d3-a456-426614174000", "s" -> "x"|>,
  TestID -> "Router-number-boolean-uuid-string-params-coerced"
]

VerificationTest[
  APIRouterTests`sendRequest[typesRouter,
      HTTPRequest["http://localhost" <> #, <|"Method" -> "GET"|>]]["StatusCode"] & /@ {
    "/t/1-2/true/123e4567-e89b-12d3-a456-426614174000/x",
    "/t/1/yes/123e4567-e89b-12d3-a456-426614174000/x",
    "/t/1/true/not-a-uuid/x"},
  {404, 404, 404},
  TestID -> "Router-typed-params-reject-malformed-segments"
]

(* -- Anchoring ----------------------------------------------------------------- *)

VerificationTest[
  APIRouterTests`sendRequest[
      APIRouter[{"/users" -> <|"GET" -> (jsonResponse[{}] &)|>}],
      HTTPRequest["http://localhost" <> #, <|"Method" -> "GET"|>]]["StatusCode"] & /@
    {"/users/42/extra", "/usersX", "/api/users"},
  {404, 404, 404},
  TestID -> "Router-patterns-anchored-at-both-ends"
]

(* -- Method dispatch ----------------------------------------------------------- *)

VerificationTest[
  Module[{resp = APIRouterTests`sendRequest[
            APIRouter[{"/users/{id:Integer}" ->
              <|"GET" -> (jsonResponse[#] &), "DELETE" -> (jsonResponse[#] &)|>}],
            HTTPRequest["http://localhost/users/42", <|"Method" -> "PUT"|>]]},
    {resp["StatusCode"], resp["Headers"]["allow"]}
  ],
  {405, "GET, DELETE"},
  TestID -> "Router-unhandled-method-405-with-Allow"
]

VerificationTest[
  APIRouterTests`sendRequest[
    APIRouter[{"/users/{id:Integer}" ->
      <|"GET" -> (jsonResponse[<|"method" -> "GET"|>] &),
        "DELETE" -> (jsonResponse[<|"method" -> "DELETE", "id" -> #id|>] &)|>}],
    HTTPRequest["http://localhost/users/7", <|"Method" -> "DELETE"|>]]["Body"],
  <|"method" -> "DELETE", "id" -> 7|>,
  TestID -> "Router-dispatches-on-method"
]

(* -- APIOperation -------------------------------------------------------------- *)

operationRouter = APIRouter[{
  "/users/{id:Integer}/posts" -> <|"GET" -> APIOperation[
    <|"Query" -> <|"page" -> Restricted["Integer", {1, 100}] -> 1|>|>,
    jsonResponse[<|"id" -> #id, "page" -> #page|>] &]|>
}];

VerificationTest[
  APIRouterTests`sendRequest[operationRouter,
    HTTPRequest["http://localhost/users/3/posts?page=5", <|"Method" -> "GET"|>]]["Body"],
  <|"id" -> 3, "page" -> 5|>,
  TestID -> "Router-APIOperation-query-coerced-and-merged-with-path-params"
]

VerificationTest[
  Module[{resp = APIRouterTests`sendRequest[operationRouter,
            HTTPRequest["http://localhost/users/3/posts?page=500", <|"Method" -> "GET"|>]]},
    {resp["StatusCode"], KeyTake[#, {"source", "param"}] & /@ resp["Body"]["errors"]}
  ],
  {422, {<|"source" -> "query", "param" -> "page"|>}},
  TestID -> "Router-APIOperation-invalid-query-422"
]
