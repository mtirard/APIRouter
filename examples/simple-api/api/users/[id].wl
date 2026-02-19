(* Handler for /users/{id}
   params["id"] is a String — add `:Integer` to the path string in routes.wl
   or the future herald.wl config to get automatic Integer coercion.

   GET    -> fetch user by id
   PUT    -> update user (body: JSON object)
   DELETE -> delete user
*)
<|
  "GET" -> Function[{params},
    Module[{id = params["id"]},
      HTTPResponse[200,
        ExportString[<|"id" -> id, "name" -> "Alice"|>, "RawJSON"],
        <|"Content-Type" -> "application/json"|>
      ]
    ]
  ],

  "PUT" -> Function[{params},
    Module[{id = params["id"], body = ImportString[HTTPRequestData["Body"], "RawJSON"]},
      HTTPResponse[200,
        ExportString[<|"id" -> id, "name" -> body["name"], "updated" -> True|>, "RawJSON"],
        <|"Content-Type" -> "application/json"|>
      ]
    ]
  ],

  "DELETE" -> Function[{params},
    HTTPResponse[204, ""]
  ]
|>
