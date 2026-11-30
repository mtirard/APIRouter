(* api/users/[id].wl - handler for /users/{id}
   #id is a String by default. To get Integer coercion, use {id:Integer}
   in the path string of a config-based route. *)
<|

  "GET" -> Function[
    HTTPResponse[200,
      ExportString[<|"id" -> #id, "name" -> "Alice"|>, "RawJSON"],
      <|"Content-Type" -> "application/json"|>]
  ],

  "PUT" -> APIOperation[
    <|"Body" -> <|
      "name"  -> "String",
      "email" -> <|"Interpreter" -> "EmailAddress", "Required" -> False|>
    |>|>,
    Function[
      HTTPResponse[200,
        ExportString[
          <|"id" -> #id, "name" -> #Body["name"], "updated" -> True|>,
          "RawJSON"],
        <|"Content-Type" -> "application/json"|>]
    ]
  ],

  "DELETE" -> Function[HTTPResponse[204, ""]]

|>
