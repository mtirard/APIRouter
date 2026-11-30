(* Runtime.wlt - end-to-end tests of Herald`MethodDispatch through GenerateHTTPResponse *)

$HeraldRoot = DirectoryName[$InputFileName] <> "../";
Get[$HeraldRoot <> "Kernel/Herald.wl"];
Get[$HeraldRoot <> "Tests/HTTPTestHelpers.wl"];

usersDispatcher = URLDispatcher[{
  StartOfString ~~ "/users" ~~ EndOfString :>
    Herald`MethodDispatch[
      <|"GET" -> Herald`Endpoint[
          <|"Query" -> <|"page" -> "Integer" -> 1|>|>,
          HTTPResponse[ExportString[<|"page" -> #page|>, "RawJSON"],
            <|"ContentType" -> "application/json"|>] &],
        "POST" -> Herald`Endpoint[
          <|"Body" -> <|"name" -> "String"|>|>,
          HTTPResponse[ExportString[<|"name" -> #Body["name"]|>, "RawJSON"],
            <|"StatusCode" -> 201, "ContentType" -> "application/json"|>] &]|>,
      <||>]
}];

(* -- 405 ----------------------------------------------------------------------- *)

VerificationTest[
  KeyTake[
    HeraldTests`sendRequest[usersDispatcher,
      HTTPRequest["http://localhost/users", <|"Method" -> "DELETE"|>]],
    {"StatusCode", "Headers"}
  ] // MapAt[Lookup[#, "allow"] &, "Headers"],
  <|"StatusCode" -> 405, "Headers" -> "GET, POST"|>,
  TestID -> "Runtime-unsupported-method-405-with-Allow"
]

(* -- 422 query validation ------------------------------------------------------ *)

VerificationTest[
  Module[{resp = HeraldTests`sendRequest[usersDispatcher,
            HTTPRequest["http://localhost/users?page=abc", <|"Method" -> "GET"|>]]},
    {resp["StatusCode"], resp["ContentType"],
     KeyTake[#, {"source", "param"}] & /@ resp["Body"]["errors"],
     StringQ[resp["Body"]["errors"][[1, "message"]]]}
  ],
  {422, "application/json", {<|"source" -> "query", "param" -> "page"|>}, True},
  TestID -> "Runtime-invalid-query-param-422-json-errors"
]

(* -- 400 unparsable body ------------------------------------------------------- *)

VerificationTest[
  Module[{resp = HeraldTests`sendRequest[usersDispatcher,
            HTTPRequest["http://localhost/users",
              <|"Method" -> "POST", "Body" -> "{not json"|>]]},
    {resp["StatusCode"], resp["ContentType"],
     KeyTake[#, {"source", "param"}] & /@ resp["Body"]["errors"]}
  ],
  {400, "application/json", {<|"source" -> "body", "param" -> Null|>}},
  TestID -> "Runtime-unparsable-json-body-400"
]

(* -- Valid body reaches the handler -------------------------------------------- *)

VerificationTest[
  KeyTake[
    HeraldTests`sendRequest[usersDispatcher,
      HTTPRequest["http://localhost/users",
        <|"Method" -> "POST", "Body" -> "{\"name\":\"Ada\"}"|>]],
    {"StatusCode", "Body"}
  ],
  <|"StatusCode" -> 201, "Body" -> <|"name" -> "Ada"|>|>,
  TestID -> "Runtime-valid-json-body-reaches-handler"
]
