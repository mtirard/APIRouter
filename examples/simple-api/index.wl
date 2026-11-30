(* index.wl - WWE endpoint file for the simple-api example.
   The route table is inline; Once builds the router once per kernel.
   Handlers return plain values: an Association or List becomes a JSON body,
   Null becomes 204. *)

PacletDirectoryLoad[FileNameJoin[{DirectoryName[$InputFileName], "..", ".."}]];

Needs["MaximilienTirard`APIRouter`"];

Once[
  APIRouter[{

    "/users" -> <|
      "GET" -> APIOperation[
        <|"Query" -> <|
          "page"  -> "Integer" -> 1,
          "limit" -> Restricted["Integer", {1, 100}] -> 20,
          "sort"  -> Restricted["String", {{"asc", "desc"}}] -> "asc"
        |>|>,
        <|"page" -> #page, "limit" -> #limit, "sort" -> #sort,
          "users" -> {<|"id" -> 1, "name" -> "Alice"|>, <|"id" -> 2, "name" -> "Bob"|>}|> &],
      "POST" -> APIOperation[
        <|"Status" -> 201,
          "Body"   -> <|"name" -> "String", "email" -> "EmailAddress"|>|>,
        <|"id" -> 3, "name" -> #Body["name"], "email" -> ToString[#Body["email"]]|> &]
    |>,

    "/users/{id:Integer}" -> <|
      "GET" -> (<|"id" -> #id, "name" -> "Alice"|> &),
      "PUT" -> APIOperation[
        <|"Body" -> <|
          "name"  -> "String",
          "email" -> <|"Interpreter" -> "EmailAddress", "Required" -> False|>
        |>|>,
        <|"id" -> #id, "name" -> #Body["name"], "updated" -> True|> &],
      "DELETE" -> (Null &)
    |>

  }]
]
