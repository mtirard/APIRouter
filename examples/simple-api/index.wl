(* index.wl - WWE endpoint file for the simple-api example.
   The route table is inline; Once builds the router once per kernel. *)

PacletDirectoryLoad[FileNameJoin[{DirectoryName[$InputFileName], "..", ".."}]];

Needs["MaximilienTirard`APIRouter`"];

Once[
  Module[{json},
    json[expr_, status_ : 200] :=
      HTTPResponse[ExportString[expr, "RawJSON"],
        <|"StatusCode" -> status, "ContentType" -> "application/json"|>];

    APIRouter[{

      "/users" -> <|
        "GET" -> APIOperation[
          <|"Query" -> <|
            "page"  -> "Integer" -> 1,
            "limit" -> Restricted["Integer", {1, 100}] -> 20,
            "sort"  -> Restricted["String", {{"asc", "desc"}}] -> "asc"
          |>|>,
          json[<|"page" -> #page, "limit" -> #limit, "sort" -> #sort,
            "users" -> {<|"id" -> 1, "name" -> "Alice"|>, <|"id" -> 2, "name" -> "Bob"|>}|>] &],
        "POST" -> APIOperation[
          <|"Body" -> <|"name" -> "String", "email" -> "EmailAddress"|>|>,
          json[<|"id" -> 3, "name" -> #Body["name"], "email" -> ToString[#Body["email"]]|>,
            201] &]
      |>,

      "/users/{id:Integer}" -> <|
        "GET" -> (json[<|"id" -> #id, "name" -> "Alice"|>] &),
        "PUT" -> APIOperation[
          <|"Body" -> <|
            "name"  -> "String",
            "email" -> <|"Interpreter" -> "EmailAddress", "Required" -> False|>
          |>|>,
          json[<|"id" -> #id, "name" -> #Body["name"], "updated" -> True|>] &],
        "DELETE" -> (HTTPResponse["", <|"StatusCode" -> 204|>] &)
      |>

    }]
  ]
]
