(* Handler for /users
   GET  -> list users
   POST -> create user (body: JSON object with "name" key)
*)
<|
  "GET" -> Function[{params},
    HTTPResponse[200,
      ExportString[
        {<|"id" -> 1, "name" -> "Alice"|>, <|"id" -> 2, "name" -> "Bob"|>},
        "RawJSON"
      ],
      <|"Content-Type" -> "application/json"|>
    ]
  ],

  "POST" -> Function[{params},
    Module[{body = ImportString[HTTPRequestData["Body"], "RawJSON"]},
      HTTPResponse[201,
        ExportString[<|"id" -> 3, "name" -> body["name"]|>, "RawJSON"],
        <|"Content-Type" -> "application/json"|>
      ]
    ]
  ]
|>
