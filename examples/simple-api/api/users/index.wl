(* Handler for /users
   GET  -> list users
   POST -> create user (body: JSON object with "name" key)
*)
<|
  "GET" -> Function[{params},
    HTTPResponse[200,
      ExportForm[
        {<|"id" -> 1, "name" -> "Alice"|>, <|"id" -> 2, "name" -> "Bob"|>},
        "JSON"
      ],
      <|"Content-Type" -> "application/json"|>
    ]
  ],

  "POST" -> Function[{params},
    Module[{body = ImportString[HTTPRequestData["Body"], "JSON"]},
      HTTPResponse[201,
        ExportForm[<|"id" -> 3, "name" -> body["name"]|>, "JSON"],
        <|"Content-Type" -> "application/json"|>
      ]
    ]
  ]
|>
