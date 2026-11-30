(* APIRouter.wl - Primary context of the MaximilienTirard/APIRouter paclet.
   Loaded by Needs["MaximilienTirard`APIRouter`"].
   Exports APIRouter, APIOperation, APIRouterValidate and OpenAPISpecification.
   Method dispatch is private
   (MaximilienTirard`APIRouter`Private`MethodDispatch).
*)

BeginPackage["MaximilienTirard`APIRouter`"]

APIRouter::usage =
  "APIRouter[routes] returns a URLDispatcher for the route table routes, a list of \
rules path -> <|method -> handler, ...|>. path is a string such as \"/users\" or \
\"/users/{id:Integer}\"; {param} segments match one path segment and {param:Type} \
restricts and coerces it, with Type one of String (default), Integer, Number, Boolean, \
UUID. Every pattern is anchored to the whole path. method is an HTTP method string; \
handler is a Function, a symbol or an APIOperation, called with an Association of \
path parameters. A request with an unhandled method gets 405 with an Allow header. \
A handler's return value becomes the response: an Association or List is sent as JSON, \
Null as 204 with no body, and an HTTPResponse unchanged; anything else (including a \
String) gives 500 and an APIRouter::badReturn message.";

APIOperation::usage =
  "APIOperation[spec, handler] wraps a handler Function with a validation spec. \
spec is an Association with optional keys \"Query\", \"Body\" and \"Status\". \
\"Status\" -> code sets the status of a JSON response built from an Association or \
List return value (default 200). \
\"Query\" -> <|name -> queryParamSpec, ...|> validates and coerces URL query parameters \
(merged into the params Association). \"Body\" -> bodySpec validates the JSON request \
body (available as #Body in the handler). APIOperation[<||>, handler] is valid and applies \
no validation beyond plain Function.";

APIRouterValidate::usage =
  "APIRouterValidate[routes] returns the list of problems in the route table routes as \
Failure objects, {} when the table is valid. Each Failure has the offending \"Path\" \
and, where relevant, \"Method\". APIRouter[routes] runs the same checks.";

OpenAPISpecification::usage =
  "OpenAPISpecification[routes, info] returns an OpenAPI 3.1 document, as an \
Association, for the route table routes accepted by APIRouter. info is the OpenAPI \
info object, e.g. <|\"title\" -> \"My API\", \"version\" -> \"1.0.0\"|>. Paths appear \
in {param} form with typed path parameters; every handled method is an operation. \
The APIOperation spec keys \"Summary\", \"Description\", \"Tags\", \"OperationId\" and \
\"Path\" (<|param -> description|>) document the operation and are ignored when \
serving requests. \"Query\" specs become query parameters and \"Body\" specs a JSON \
Schema request body; Interpreter types other than String, Integer, Number, Boolean, \
EmailAddress, Restricted, CompoundElement and RepeatingElement get a permissive schema \
and an APIRouter::unmappedInterpreter warning. \"Responses\" -> <|status -> bodySpec|> \
adds response schemas (documentation only; Null for no body). The success response uses \
\"Status\" (default 200), and the router's own 400, 422 and 405 responses are listed. \
Serve the document from an ordinary route whose handler returns it.";

Begin["`Private`"]

$ValidMethods = {"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"};

(* -- Query param spec normalisation ------------------------------------------- *)

(* Normalise a single query param spec to a canonical Association.
   Accepted forms:
     "Integer"                       required, type "Integer"
     Restricted["Integer", {1,100}]  required, restricted type
     "Integer" -> 1                  optional with default 1
     Restricted[...] -> 1            optional restricted with default
     <|"Interpreter"->..., ...|>     already canonical *)
normaliseQuerySpec[spec_Association] := spec
normaliseQuerySpec[Rule[type_, default_]] :=
  <|"Interpreter" -> type, "Required" -> False, "Default" -> default|>
normaliseQuerySpec[type_] :=
  <|"Interpreter" -> type, "Required" -> True|>

(* -- Body field spec normalisation -------------------------------------------- *)

(* Normalise a body field spec to {interpSpec, required, hasDefault, default}.
   Accepted forms:
     "String"                                             required
     "EmailAddress"                                       required
     CompoundElement[...]                                 required, nested spec
     <|"Interpreter" -> ..., "Required" -> False, ...|>  association form *)
normaliseBodyFieldSpec[assoc_Association] :=
  { Lookup[assoc, "Interpreter", "String"],
    Lookup[assoc, "Required",    True],
    KeyExistsQ[assoc, "Default"],
    Lookup[assoc, "Default",     None] }
normaliseBodyFieldSpec[spec_] :=
  {spec, True, False, None}

(* -- Query validation ---------------------------------------------------------- *)

(* Validate and coerce all declared query params from the current request.
   Returns {coercedAssociation, errorList}. *)
validateQuery[querySpec_Association] :=
  Module[{queryData = Association[HTTPRequestData["Query"]],
          errors = {}, coerced = <||>},
    KeyValueMap[
      Function[{name, rawSpec},
        Module[{spec = normaliseQuerySpec[rawSpec],
                interp, required, hasDefault, default, raw, result},
          interp     = spec["Interpreter"];
          required   = Lookup[spec, "Required",  True];
          hasDefault = KeyExistsQ[spec, "Default"];
          default    = Lookup[spec, "Default",   None];
          raw        = Lookup[queryData, name,   Missing[]];
          Which[
            MissingQ[raw] && required && !hasDefault,
              AppendTo[errors,
                <|"source" -> "query", "param" -> name,
                  "message" -> "Parameter is required"|>],
            MissingQ[raw] && hasDefault,
              AssociateTo[coerced, name -> default],
            MissingQ[raw],
              AssociateTo[coerced, name -> Missing["KeyAbsent", name]],
            True,
              result = Quiet[Interpreter[interp][raw]];
              If[FailureQ[result],
                AppendTo[errors,
                  <|"source" -> "query", "param" -> name,
                    "message" -> result["Message"]|>],
                AssociateTo[coerced, name -> result]
              ]
          ]
        ]
      ],
      querySpec
    ];
    {coerced, errors}
  ]

(* -- Body validation ----------------------------------------------------------- *)

(* Validate and coerce the JSON request body against bodySpec.
   Returns {coercedBody, errorList}.
   coercedBody is Missing["UnparsableJSON"] when the body is not valid JSON,
   and Missing[] when it fails validation. Error "param" is Null (JSON null)
   for errors that concern the body as a whole.

   bodySpec can be:
     - A plain Association of field specs (extended form, supports per-field
       Required/Default via association form values). All valid Interpreter types
       accepted, including "EmailAddress", "URL", "PhoneNumber", CompoundElement,
       RepeatingElement, etc. APIRouter wraps it in CompoundElement automatically.
     - Any direct Interpreter spec: CompoundElement[...], RepeatingElement[...],
       a type string like "String", etc. *)
validateBody[bodySpec_] :=
  Module[{rawBody = HTTPRequestData["Body"], parsed},

    (* Parse JSON - empty body is treated as an empty association *)
    parsed = If[rawBody === "" || rawBody === None,
      <||>,
      Module[{p = Quiet[Check[ImportString[rawBody, "RawJSON"], $Failed]]},
        If[p === $Failed || FailureQ[p],
          Return[{Missing["UnparsableJSON"],
            {<|"source" -> "body", "param" -> Null,
               "message" -> "Request body is not valid JSON"|>}}]
        ];
        p
      ]
    ];

    Which[

      (* -- Extended Association form ------------------------------------------
         Each field value is either a direct Interpreter spec or an Association
         with "Interpreter", "Required", "Default" keys (mirrors APIFunction).
         Interpreter[CompoundElement[...]] returns a partial result where each
         field is its coerced value, a Failure object, or Missing["NoInput"]
         (absent from input). We collect all field errors in one pass. *)
      AssociationQ[bodySpec],
        Module[{norms, interpAssoc, result, errors = {}, finalBody = <||>},
          norms      = Map[normaliseBodyFieldSpec, bodySpec];
          interpAssoc = Map[First, norms];
          result     = Quiet[Interpreter[CompoundElement[interpAssoc]][parsed]];
          KeyValueMap[
            Function[{field, norm},
              Module[{val = result[field],
                      required = norm[[2]], hasDefault = norm[[3]], default = norm[[4]]},
                Which[
                  FailureQ[val],
                    AppendTo[errors,
                      <|"source" -> "body", "param" -> field,
                        "message" -> val["Message"]|>],
                  val === Missing["NoInput"] && required && !hasDefault,
                    AppendTo[errors,
                      <|"source" -> "body", "param" -> field,
                        "message" -> "Field is required"|>],
                  val === Missing["NoInput"] && hasDefault,
                    AssociateTo[finalBody, field -> default],
                  val === Missing["NoInput"],
                    Null,  (* optional, absent - omit from finalBody *)
                  True,
                    AssociateTo[finalBody, field -> val]
                ]
              ]
            ],
            norms
          ];
          If[errors =!= {}, {Missing[], errors}, {finalBody, {}}]
        ],

      (* -- Direct Interpreter spec --------------------------------------------
         CompoundElement, RepeatingElement, type string, etc.
         Applied as-is; a Failure yields a single error. *)
      True,
        Module[{result = Quiet[Interpreter[bodySpec][parsed]]},
          If[FailureQ[result],
            {Missing[],
              {<|"source" -> "body", "param" -> Null,
                 "message" -> result["Message"]|>}},
            {result, {}}
          ]
        ]
    ]
  ]

(* -- Error responses ----------------------------------------------------------- *)

(* JSON error envelope <|"errors" -> {<|"source", "param", "message"|>, ...}|>.
   HTTPResponse takes the body first and the status in the metadata Association;
   HTTPResponse[status, body, ...] does not evaluate to a response and is served
   as a 200 text/plain dump of the unevaluated expression. *)
validationErrorResponse[status_Integer, errors_List] :=
  HTTPResponse[
    ExportString[<|"errors" -> errors|>, "RawJSON"],
    <|"StatusCode" -> status, "ContentType" -> "application/json"|>]

(* -- APIOperation dispatch ------------------------------------------------------ *)

dispatchOperation[APIOperation[spec_Association, fn_], pathParams_Association] :=
  Module[{hasQuery = KeyExistsQ[spec, "Query"],
          hasBody  = KeyExistsQ[spec, "Body"],
          queryCoerced, queryErrors, bodyResult, bodyErrors,
          allErrors, mergedParams},
    {queryCoerced, queryErrors} =
      If[hasQuery, validateQuery[spec["Query"]], {<||>, {}}];
    {bodyResult, bodyErrors} =
      If[hasBody,  validateBody[spec["Body"]],  {Missing[], {}}];

    allErrors = Join[queryErrors, bodyErrors];
    Which[
      bodyResult === Missing["UnparsableJSON"],
        validationErrorResponse[400, allErrors],
      allErrors =!= {},
        validationErrorResponse[422, allErrors],
      True,
      (* Merge path params + coerced query params; body at "Body" key *)
      mergedParams = Join[pathParams, queryCoerced];
      If[hasBody, mergedParams = Append[mergedParams, "Body" -> bodyResult]];
      fn[mergedParams]
    ]
  ]

(* -- Return-value conversion ---------------------------------------------------- *)

(* toResponse[status, result] turns a handler's return value into an HTTPResponse:
     Association or List  JSON body, application/json, with the given status
     Null                 204, empty body, no Content-Type header
     valid HTTPResponse   unchanged
     anything else        500 plus an APIRouter::badReturn warning
   Strings are deliberately not converted: a String could be meant as plain text
   or as JSON. A valid HTTPResponse is one that reports an integer status code;
   forms such as HTTPResponse[404, body] stay unevaluated and do not. *)
toResponse[status_Integer, result_ /; AssociationQ[result] || ListQ[result]] :=
  With[{json = Quiet[ExportString[result, "RawJSON"]]},
    If[StringQ[json],
      HTTPResponse[json,
        <|"StatusCode" -> status, "ContentType" -> "application/json"|>],
      badReturnResponse[result]
    ]
  ]
toResponse[_, Null] :=
  HTTPResponse["", <|"StatusCode" -> 204, "ContentType" -> None|>]
toResponse[_, result_HTTPResponse] /; IntegerQ[Quiet[result["StatusCode"]]] :=
  result
toResponse[_, result_] :=
  badReturnResponse[result]

badReturnResponse[result_] := (
  APIRouterWarn["badReturn", HTTPRequestData["Method"], HTTPRequestData["PathString"],
    Short[InputForm[result], 2]];
  internalErrorResponse[]
)

(* Generic JSON 500, shared by bad handler returns and the router built from an
   invalid route table. *)
internalErrorResponse[] :=
  HTTPResponse[ExportString[<|"error" -> "Internal Server Error"|>, "RawJSON"],
    <|"StatusCode" -> 500, "ContentType" -> "application/json"|>]

(* -- Method dispatch ------------------------------------------------------------ *)

(* MethodDispatch[handlers, pathParams] dispatches the current HTTP request to the
   handler matching the request method. handlers is an Association mapping HTTP
   method strings to Functions or APIOperation[spec, fn] values. pathParams is an
   Association of path parameters, already type-coerced. Returns a 405 response with
   an Allow header if the method is not handled. *)
MethodDispatch[handlers_Association, pathParams_Association] :=
  Module[{method, handler},
    method  = HTTPRequestData["Method"];
    handler = Lookup[handlers, method, Missing["KeyAbsent", method]];
    Which[
      MissingQ[handler],
        HTTPResponse["Method Not Allowed",
          <|"StatusCode"  -> 405,
            "ContentType" -> "text/plain",
            "Headers"     -> {"Allow" -> StringRiffle[Keys[handlers], ", "]}|>],
      MatchQ[handler, APIOperation[_Association, _]],
        toResponse[Lookup[First[handler], "Status", 200],
          dispatchOperation[handler, pathParams]],
      True,
        toResponse[200, handler[pathParams]]
    ]
  ]

End[]

EndPackage[]

(* Message registry and router construction. They define symbols in
   MaximilienTirard`APIRouter`Private`. *)
Get[FileNameJoin[{DirectoryName[$InputFileName], #}]] & /@
  {"Errors.wl", "Router.wl", "OpenAPI.wl"};
