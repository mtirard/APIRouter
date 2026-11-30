(* api/users/index.wl - handler for GET /users and POST /users *)
<|

  "GET" -> APIOperation[
    <|"Query" -> <|
      "page"  -> "Integer" -> 1,
      "limit" -> Restricted["Integer", {1, 100}] -> 20,
      "sort"  -> Restricted["String", {{"asc", "desc"}}] -> "asc"
    |>|>,
    Function[
      HTTPResponse[200,
        ExportString[
          <|"page"  -> #page,
            "limit" -> #limit,
            "sort"  -> #sort,
            "users" -> {
              <|"id" -> 1, "name" -> "Alice"|>,
              <|"id" -> 2, "name" -> "Bob"|>
            }|>,
          "RawJSON"],
        <|"Content-Type" -> "application/json"|>]
    ]
  ],

  "POST" -> APIOperation[
    <|"Body" -> <|
      "name"  -> "String",
      "email" -> "EmailAddress"
    |>|>,
    Function[
      HTTPResponse[201,
        ExportString[
          <|"id" -> 3, "name" -> #Body["name"], "email" -> ToString[#Body["email"]]|>,
          "RawJSON"],
        <|"Content-Type" -> "application/json"|>]
    ]
  ]

|>
