(* OpenAPISchemas.wlt - OpenAPISpecification: query, body and response schemas *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];
Get[FileNameJoin[{DirectoryName[$InputFileName], "HTTPTestHelpers.wl"}]];

info = <|"title" -> "Users API", "version" -> "1.0.0"|>;

(* The operation object for one method on one route. *)
operation[handler_, method_String : "GET"] :=
  OpenAPISpecification[{"/items" -> <|method -> handler|>}, info]["paths", "/items",
    ToLowerCase[method]]

(* -- Query parameters ---------------------------------------------------------- *)

VerificationTest[
  operation[APIOperation[<|"Query" -> <|
      "q"     -> "String",
      "page"  -> "Integer" -> 1,
      "limit" -> Restricted["Integer", {1, 100}] -> 20,
      "sort"  -> Restricted["String", {{"asc", "desc"}}],
      "min"   -> Restricted["Number", {0, Infinity}],
      "flag"  -> <|"Interpreter" -> "Boolean", "Required" -> False,
                   "Help" -> "Include archived items"|>|>|>,
    {} &]]["parameters"],
  {
    <|"name" -> "q", "in" -> "query", "required" -> True,
      "schema" -> <|"type" -> "string"|>|>,
    <|"name" -> "page", "in" -> "query", "required" -> False,
      "schema" -> <|"type" -> "integer", "default" -> 1|>|>,
    <|"name" -> "limit", "in" -> "query", "required" -> False,
      "schema" -> <|"type" -> "integer", "minimum" -> 1, "maximum" -> 100,
                    "default" -> 20|>|>,
    <|"name" -> "sort", "in" -> "query", "required" -> True,
      "schema" -> <|"type" -> "string", "enum" -> {"asc", "desc"}|>|>,
    <|"name" -> "min", "in" -> "query", "required" -> True,
      "schema" -> <|"type" -> "number", "minimum" -> 0|>|>,
    <|"name" -> "flag", "in" -> "query", "required" -> False,
      "description" -> "Include archived items",
      "schema" -> <|"type" -> "boolean"|>|>
  },
  TestID -> "OpenAPISchemas-query-parameters"
]

VerificationTest[
  OpenAPISpecification[{"/users/{id:Integer}" -> <|"GET" -> APIOperation[
      <|"Query" -> <|"fields" -> "String"|>|>, {} &]|>}, info][[
    "paths", "/users/{id}", "get", "parameters", All, {"name", "in"}]],
  {<|"name" -> "id", "in" -> "path"|>, <|"name" -> "fields", "in" -> "query"|>},
  TestID -> "OpenAPISchemas-query-parameters-follow-path-parameters"
]

(* -- Request body -------------------------------------------------------------- *)

VerificationTest[
  operation[APIOperation[<|"Body" -> <|
      "name"  -> "String",
      "email" -> "EmailAddress",
      "age"   -> <|"Interpreter" -> "Integer", "Required" -> False|>,
      "role"  -> <|"Interpreter" -> "String", "Default" -> "member"|>,
      "score" -> "Number",
      "admin" -> "Boolean"|>|>, {} &], "POST"]["requestBody"],
  <|"required" -> True,
    "content" -> <|"application/json" -> <|"schema" -> <|
      "type" -> "object",
      "properties" -> <|
        "name"  -> <|"type" -> "string"|>,
        "email" -> <|"type" -> "string", "format" -> "email"|>,
        "age"   -> <|"type" -> "integer"|>,
        "role"  -> <|"type" -> "string", "default" -> "member"|>,
        "score" -> <|"type" -> "number"|>,
        "admin" -> <|"type" -> "boolean"|>|>,
      "required" -> {"name", "email", "score", "admin"}|>|>|>|>,
  TestID -> "OpenAPISchemas-plain-association-body"
]

(* A direct CompoundElement passes absent fields through as Missing["NoInput"], so
   its fields are not required. *)
VerificationTest[
  operation[APIOperation[<|"Body" -> CompoundElement[<|
      "name" -> "String",
      "tags" -> RepeatingElement["String"],
      "addr" -> CompoundElement[<|"city" -> "String"|>],
      "pts"  -> RepeatingElement[CompoundElement[<|"x" -> "Number"|>], {1, 10}]|>]|>,
    {} &], "POST"][["requestBody", "content", "application/json", "schema"]],
  <|"type" -> "object",
    "properties" -> <|
      "name" -> <|"type" -> "string"|>,
      "tags" -> <|"type" -> "array", "items" -> <|"type" -> "string"|>|>,
      "addr" -> <|"type" -> "object",
                  "properties" -> <|"city" -> <|"type" -> "string"|>|>|>,
      "pts"  -> <|"type" -> "array",
                  "items" -> <|"type" -> "object",
                               "properties" -> <|"x" -> <|"type" -> "number"|>|>|>,
                  "minItems" -> 1, "maxItems" -> 10|>|>|>,
  TestID -> "OpenAPISchemas-nested-CompoundElement-RepeatingElement-body"
]

VerificationTest[
  operation[APIOperation[<|"Body" -> <|
      "addr" -> <|"Interpreter" -> CompoundElement[<|"city" -> "String"|>],
                  "Required" -> False|>|>|>, {} &], "POST"][[
    "requestBody", "content", "application/json", "schema"]],
  <|"type" -> "object",
    "properties" -> <|"addr" -> <|"type" -> "object",
      "properties" -> <|"city" -> <|"type" -> "string"|>|>|>|>|>,
  TestID -> "OpenAPISchemas-plain-association-body-nesting-CompoundElement"
]

VerificationTest[
  KeyExistsQ[operation[{} &], "requestBody"],
  False,
  TestID -> "OpenAPISchemas-no-requestBody-without-body-spec"
]

(* -- Unmapped interpreters ----------------------------------------------------- *)

VerificationTest[
  operation[APIOperation[<|"Body" -> <|"phone" -> "PhoneNumber"|>|>, {} &], "POST"][[
    "requestBody", "content", "application/json", "schema", "properties", "phone"]],
  <|"description" -> "Wolfram Language Interpreter type: PhoneNumber"|>,
  {APIRouter::unmappedInterpreter},
  TestID -> "OpenAPISchemas-unmapped-interpreter-permissive-schema-and-warning"
]

VerificationTest[
  operation[APIOperation[<|"Query" -> <|"when" -> "Date"|>|>, {} &]][[
    "parameters", 1, "schema"]],
  <|"description" -> "Wolfram Language Interpreter type: Date"|>,
  {APIRouter::unmappedInterpreter},
  TestID -> "OpenAPISchemas-unmapped-query-interpreter"
]

(* -- Responses ----------------------------------------------------------------- *)

VerificationTest[
  Keys[operation[{} &]["responses"]],
  {"200", "405"},
  TestID -> "OpenAPISchemas-plain-handler-responses"
]

VerificationTest[
  operation[{} &][["responses", "405", "description"]],
  "Method Not Allowed",
  TestID -> "OpenAPISchemas-405-documented"
]

VerificationTest[
  Keys[operation[APIOperation[<|"Status" -> 201, "Body" -> <|"name" -> "String"|>|>,
    {} &], "POST"]["responses"]],
  {"201", "400", "405", "422"},
  TestID -> "OpenAPISchemas-status-and-body-error-responses"
]

VerificationTest[
  Keys[operation[APIOperation[<|"Query" -> <|"page" -> "Integer" -> 1|>|>, {} &]][
    "responses"]],
  {"200", "405", "422"},
  TestID -> "OpenAPISchemas-query-validation-lists-422-only"
]

VerificationTest[
  operation[APIOperation[<|"Query" -> <|"page" -> "Integer"|>|>, {} &]][[
    "responses", "422", "content", "application/json", "schema"]],
  <|"type" -> "object",
    "properties" -> <|"errors" -> <|
      "type" -> "array",
      "items" -> <|"type" -> "object",
        "properties" -> <|
          "source"  -> <|"type" -> "string", "enum" -> {"query", "body"}|>,
          "param"   -> <|"type" -> {"string", "null"}|>,
          "message" -> <|"type" -> "string"|>|>,
        "required" -> {"source", "param", "message"}|>|>|>,
    "required" -> {"errors"}|>,
  TestID -> "OpenAPISchemas-errors-envelope-schema"
]

VerificationTest[
  operation[APIOperation[<|"Responses" -> <|
      200 -> <|"id" -> "Integer", "name" -> "String"|>,
      404 -> CompoundElement[<|"error" -> "String"|>]|>|>, {} &]]["responses"],
  <|"200" -> <|"description" -> "OK",
      "content" -> <|"application/json" -> <|"schema" -> <|
        "type" -> "object",
        "properties" -> <|"id" -> <|"type" -> "integer"|>,
                          "name" -> <|"type" -> "string"|>|>,
        "required" -> {"id", "name"}|>|>|>|>,
    "404" -> <|"description" -> "Not Found",
      "content" -> <|"application/json" -> <|"schema" -> <|
        "type" -> "object",
        "properties" -> <|"error" -> <|"type" -> "string"|>|>|>|>|>|>,
    "405" -> <|"description" -> "Method Not Allowed",
      "content" -> <|"text/plain" -> <|"schema" -> <|"type" -> "string"|>|>|>|>|>,
  TestID -> "OpenAPISchemas-Responses-key-response-schemas"
]

VerificationTest[
  Keys[operation[APIOperation[<|"Responses" -> <|204 -> Null|>|>, Null &],
    "DELETE"]["responses"]],
  {"204", "405"},
  TestID -> "OpenAPISchemas-declared-204-replaces-default-200"
]

VerificationTest[
  operation[APIOperation[<|"Status" -> 204|>, Null &], "DELETE"][["responses", "204"]],
  <|"description" -> "No Content"|>,
  TestID -> "OpenAPISchemas-Status-204-without-content"
]

VerificationTest[
  KeyTake[
    APIRouterTests`sendRequest[
      APIRouter[{"/items" -> <|"GET" -> APIOperation[
        <|"Responses" -> <|200 -> <|"id" -> "Integer"|>|>|>, <|"other" -> "x"|> &]|>}],
      HTTPRequest["http://localhost/items", <|"Method" -> "GET"|>]],
    {"StatusCode", "Body"}],
  <|"StatusCode" -> 200, "Body" -> <|"other" -> "x"|>|>,
  TestID -> "OpenAPISchemas-Responses-not-checked-when-serving"
]

(* -- Robustness ---------------------------------------------------------------- *)

VerificationTest[
  Keys[OpenAPISpecification[{"/ok" -> <|"GET" -> ({} &)|>, "/bad" -> 42, "junk"},
    info]["paths"]],
  {"/ok"},
  TestID -> "OpenAPISchemas-invalid-route-items-skipped"
]
