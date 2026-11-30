(* OpenAPI.wlt - OpenAPISpecification[routes, info] *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];
Get[FileNameJoin[{DirectoryName[$InputFileName], "HTTPTestHelpers.wl"}]];

info = <|"title" -> "Users API", "version" -> "1.2.0"|>;

(* -- Document skeleton --------------------------------------------------------- *)

VerificationTest[
  KeyTake[
    OpenAPISpecification[{"/users" -> <|"GET" -> ({} &)|>}, info],
    {"openapi", "info"}],
  <|"openapi" -> "3.1.0", "info" -> <|"title" -> "Users API", "version" -> "1.2.0"|>|>,
  TestID -> "OpenAPI-openapi-version-and-info"
]

VerificationTest[
  Keys[OpenAPISpecification[
    {"/users" -> <|"GET" -> ({} &)|>, "/health" -> <|"GET" -> ({} &)|>}, info]["paths"]],
  {"/users", "/health"},
  TestID -> "OpenAPI-paths-keyed-by-route-path"
]

(* -- Nesting and {param} form -------------------------------------------------- *)

VerificationTest[
  Keys[OpenAPISpecification[{
    "/users" -> {
      "" -> <|"GET" -> ({} &)|>,
      "/{id:Integer}" -> {
        "" -> <|"GET" -> ({} &)|>,
        "/posts/{slug}" -> <|"GET" -> ({} &)|>}}},
    info]["paths"]],
  {"/users", "/users/{id}", "/users/{id}/posts/{slug}"},
  TestID -> "OpenAPI-nested-routes-under-full-paths-without-type-annotations"
]

(* -- Operations ---------------------------------------------------------------- *)

namedHandler[params_] := {}

VerificationTest[
  Keys[OpenAPISpecification[{
    "/users/{id:Integer}" -> <|
      "GET"    -> ({} &),
      "PUT"    -> APIOperation[<|"Body" -> <|"name" -> "String"|>|>, ({} &)],
      "DELETE" -> namedHandler|>},
    info]["paths", "/users/{id}"]],
  {"get", "put", "delete"},
  TestID -> "OpenAPI-every-handled-method-is-an-operation"
]

(* -- Path parameters ----------------------------------------------------------- *)

VerificationTest[
  OpenAPISpecification[
    {"/t/{s}/{i:Integer}/{n:Number}/{b:Boolean}/{u:UUID}" -> <|"GET" -> ({} &)|>},
    info]["paths", "/t/{s}/{i}/{n}/{b}/{u}", "get", "parameters"],
  {
    <|"name" -> "s", "in" -> "path", "required" -> True,
      "schema" -> <|"type" -> "string"|>|>,
    <|"name" -> "i", "in" -> "path", "required" -> True,
      "schema" -> <|"type" -> "integer"|>|>,
    <|"name" -> "n", "in" -> "path", "required" -> True,
      "schema" -> <|"type" -> "number"|>|>,
    <|"name" -> "b", "in" -> "path", "required" -> True,
      "schema" -> <|"type" -> "boolean"|>|>,
    <|"name" -> "u", "in" -> "path", "required" -> True,
      "schema" -> <|"type" -> "string", "format" -> "uuid"|>|>
  },
  TestID -> "OpenAPI-path-parameters-typed-in-path-required"
]

VerificationTest[
  KeyExistsQ[
    OpenAPISpecification[{"/health" -> <|"GET" -> ({} &)|>}, info]["paths", "/health", "get"],
    "parameters"],
  False,
  TestID -> "OpenAPI-no-parameters-key-without-path-parameters"
]

(* -- Operation metadata -------------------------------------------------------- *)

documentedRoutes = {
  "/users/{id:Integer}" -> <|"GET" -> APIOperation[
    <|"Summary"     -> "Get a user",
      "Description" -> "Returns one user by id.",
      "Tags"        -> {"users"},
      "OperationId" -> "getUser",
      "Path"        -> <|"id" -> "User id"|>|>,
    HTTPResponse[ExportString[<|"id" -> #id|>, "RawJSON"],
      <|"ContentType" -> "application/json"|>] &]|>
};

VerificationTest[
  KeyTake[
    OpenAPISpecification[documentedRoutes, info]["paths", "/users/{id}", "get"],
    {"summary", "description", "tags", "operationId"}],
  <|"summary"     -> "Get a user",
    "description" -> "Returns one user by id.",
    "tags"        -> {"users"},
    "operationId" -> "getUser"|>,
  TestID -> "OpenAPI-APIOperation-metadata-on-operation"
]

VerificationTest[
  OpenAPISpecification[documentedRoutes, info][[
    "paths", "/users/{id}", "get", "parameters", 1, "description"]],
  "User id",
  TestID -> "OpenAPI-Path-key-describes-path-parameters"
]

VerificationTest[
  KeyTake[
    APIRouterTests`sendRequest[APIRouter[documentedRoutes],
      HTTPRequest["http://localhost/users/42", <|"Method" -> "GET"|>]],
    {"StatusCode", "Body"}],
  <|"StatusCode" -> 200, "Body" -> <|"id" -> 42|>|>,
  TestID -> "OpenAPI-metadata-keys-ignored-when-serving"
]

(* -- JSON export --------------------------------------------------------------- *)

(* A route table covering every handler form, typed and nested paths, query and
   body specs. *)
exampleRoutes = {
  "/users" -> {
    "" -> <|
      "GET" -> APIOperation[
        <|"Summary" -> "List users",
          "Query" -> <|
            "page"  -> "Integer" -> 1,
            "limit" -> Restricted["Integer", {1, 100}] -> 20,
            "sort"  -> Restricted["String", {{"asc", "desc"}}] -> "asc"|>|>,
        {} &],
      "POST" -> APIOperation[
        <|"Body" -> <|"name" -> "String", "email" -> "EmailAddress"|>|>, {} &]|>,
    "/{id:Integer}" -> <|
      "GET"    -> ({} &),
      "PUT"    -> APIOperation[
        <|"Body" -> <|"name" -> "String",
            "email" -> <|"Interpreter" -> "EmailAddress", "Required" -> False|>|>|>,
        {} &],
      "DELETE" -> namedHandler|>},
  "/files/{key:UUID}" -> <|"GET" -> ({} &)|>,
  "/openapi.json" -> <|"GET" -> (OpenAPISpecification[exampleRoutes, info] &)|>
};

VerificationTest[
  ImportString[ExportString[OpenAPISpecification[exampleRoutes, info], "RawJSON"],
    "RawJSON"][["paths", "/users/{id}", "get", "parameters", 1, "schema"]],
  <|"type" -> "integer"|>,
  TestID -> "OpenAPI-document-exports-as-JSON"
]

(* The document is served by an ordinary route whose handler returns it. *)
VerificationTest[
  Module[{resp = APIRouterTests`sendRequest[APIRouter[exampleRoutes],
            HTTPRequest["http://localhost/openapi.json", <|"Method" -> "GET"|>]]},
    {resp["StatusCode"], resp["Body"]["openapi"], Keys[resp["Body"]["paths"]]}],
  {200, "3.1.0", {"/users", "/users/{id}", "/files/{key}", "/openapi.json"}},
  TestID -> "OpenAPI-document-served-from-an-ordinary-route"
]
