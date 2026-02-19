(* Herald.wl — Runtime library
   This file is loaded at startup by the API entry point (index.wl).
   It provides Herald`MethodDispatch, the only runtime dependency of generated routers.
*)

BeginPackage["Herald`"]

MethodDispatch::usage =
  "Herald`MethodDispatch[handlers, pathParams] dispatches the current HTTP request \
to the handler matching the request method. handlers is an Association mapping HTTP \
method strings to single-argument Functions. pathParams is an Association of path \
parameters, already type-coerced. Returns a 405 response with an Allow header if \
the method is not handled.";

Begin["`Private`"]

$ValidMethods = {"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"};

End[]

MethodDispatch[handlers_Association, pathParams_Association] :=
  Module[{method, handler},
    method  = HTTPRequestData["Method"];
    handler = Lookup[handlers, method, Missing["KeyAbsent", method]];
    If[MissingQ[handler],
      HTTPResponse[
        405,
        "Method Not Allowed",
        <|"Content-Type" -> "text/plain",
          "Allow"        -> StringRiffle[Keys[handlers], ", "]|>
      ],
      handler[pathParams]
    ]
  ]

EndPackage[]
