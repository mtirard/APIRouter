(* HTTPTestHelpers.wl - drive a dispatcher through GenerateHTTPResponse in a plain kernel.

   GenerateHTTPResponse[dispatcher, HTTPRequest[...]] drops the request body:
   HTTPRequestData["Body"] is None inside the dispatcher. Passing the request as an
   Association of request properties keeps it, so sendRequest converts the
   HTTPRequest to that form before dispatching. *)

BeginPackage["APIRouterTests`"]

sendRequest::usage =
  "sendRequest[dispatcher, HTTPRequest[...]] runs the request through dispatcher with \
GenerateHTTPResponse and returns <|\"StatusCode\", \"ContentType\", \"Headers\", \"Body\"|>. \
Headers is an Association with lower-case keys. Body is the decoded JSON when the \
response is application/json, otherwise the raw body string.";

Begin["`Private`"]

requestData[req_HTTPRequest] :=
  AssociationMap[req, {"Method", "PathString", "Query", "Body"}]

decodeBody[contentType_String, body_String] /;
  StringStartsQ[contentType, "application/json"] :=
  ImportString[body, "RawJSON"]
decodeBody[_, body_] := body

sendRequest[dispatcher_, req_HTTPRequest] :=
  With[{resp = GenerateHTTPResponse[dispatcher, requestData[req]]},
    <|"StatusCode"  -> resp["StatusCode"],
      "ContentType" -> resp["ContentType"],
      "Headers"     -> Association[resp["Headers"]],
      "Body"        -> decodeBody[resp["ContentType"], resp["Body"]]|>
  ]

End[]

EndPackage[]
