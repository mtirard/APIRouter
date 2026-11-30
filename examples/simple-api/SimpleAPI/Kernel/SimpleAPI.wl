(* SimpleAPI.wl - Example APIRouter project paclet: a small users API.

   Exports the route table ($Routes) and the router built from it ($Router).
   The WWE endpoint file loads this paclet with Needs and returns $Router, so the
   router is built once per kernel. Tests, APIRouterValidate and
   OpenAPISpecification use $Routes, the same route data the server uses.

   Handlers are named private functions. Each takes one Association (path params,
   coerced query params and the validated body under "Body") and returns a plain
   value: an Association becomes a JSON response, Null becomes 204. *)

BeginPackage["SimpleAPI`", {"MaximilienTirard`APIRouter`"}]

$Routes::usage =
  "$Routes is the SimpleAPI route table, as accepted by APIRouter.";

$Router::usage =
  "$Router is the URLDispatcher built from $Routes with APIRouter.";

Begin["`Private`"]

(* -- Data ------------------------------------------------------------------------ *)

(* Fixed sample data. The handlers do not persist changes: create, update and delete
   return what the result would be. *)
$users = {
  <|"id" -> 1, "name" -> "Alice", "email" -> "alice@example.com"|>,
  <|"id" -> 2, "name" -> "Bob",   "email" -> "bob@example.com"|>
};

findUser[id_Integer] := SelectFirst[$users, #["id"] === id &]

userNotFound[id_Integer] :=
  HTTPResponse[
    ExportString[<|"error" -> "User " <> ToString[id] <> " not found"|>, "RawJSON"],
    <|"StatusCode" -> 404, "ContentType" -> "application/json"|>]

(* -- Handlers -------------------------------------------------------------------- *)

listUsers[params_Association] :=
  <|"page"  -> params["page"],
    "limit" -> params["limit"],
    "users" -> Take[
      Drop[$users, UpTo[(params["page"] - 1) params["limit"]]],
      UpTo[params["limit"]]]|>

createUser[params_Association] :=
  <|"id" -> Length[$users] + 1|> ~Join~ params["Body"]

getUser[params_Association] :=
  Replace[findUser[params["id"]], _Missing :> userNotFound[params["id"]]]

updateUser[params_Association] :=
  Replace[findUser[params["id"]], {
    _Missing :> userNotFound[params["id"]],
    user_    :> Join[user, params["Body"]]}]

deleteUser[params_Association] :=
  If[MissingQ[findUser[params["id"]]], userNotFound[params["id"]], Null]

openAPIDocument[_Association] :=
  OpenAPISpecification[$Routes, <|"title" -> "SimpleAPI", "version" -> "0.1.0"|>]

(* -- Routes ---------------------------------------------------------------------- *)

$Routes = {
  "/users" -> {
    "" -> <|
      "GET" -> APIOperation[
        <|"Summary" -> "List users",
          "Query"   -> <|
            "page"  -> Restricted["Integer", {1, Infinity}] -> 1,
            "limit" -> Restricted["Integer", {1, 100}] -> 20|>|>,
        listUsers],
      "POST" -> APIOperation[
        <|"Summary" -> "Create a user",
          "Status"  -> 201,
          "Body"    -> <|"name" -> "String", "email" -> "EmailAddress"|>|>,
        createUser]
    |>,
    "/{id:Integer}" -> <|
      "GET" -> getUser,
      "PUT" -> APIOperation[
        <|"Summary" -> "Update a user",
          "Body"    -> <|
            "name"  -> <|"Interpreter" -> "String",       "Required" -> False|>,
            "email" -> <|"Interpreter" -> "EmailAddress", "Required" -> False|>|>|>,
        updateUser],
      "DELETE" -> deleteUser
    |>
  },
  "/openapi.json" -> <|"GET" -> openAPIDocument|>
};

$Router = APIRouter[$Routes];

End[]

EndPackage[]
