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
handler is a Function, a user-defined symbol or an APIOperation, called with an \
Association of path parameters. A request with an unhandled method gets 405 with an Allow header. \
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

(* Status of a JSON response built from an Association or List return value when the
   APIOperation spec has no "Status". *)
$defaultStatus = 200;

(* -- Field spec normalisation -------------------------------------------------- *)

(* Query parameter specs and body field specs normalise to one shape:
     <|"Interpreter" -> spec, "Required" -> True|False,
       ("Default" -> value), ("Help" -> text)|>
   "Default" and "Help" are present only when declared. "Required" is the effective
   rule: a field is required unless it has "Required" -> False or a "Default".
   Validation, OpenAPI parameters and OpenAPI body schemas all read this shape.

   Query parameter spec forms:
     "Integer"                       required, type "Integer"
     Restricted["Integer", {1,100}]  required, restricted type
     "Integer" -> 1                  optional with default 1
     Restricted[...] -> 1            optional restricted with default
     <|"Interpreter" -> ..., ...|>   Association form (Interpreter default "String")
   Body field spec forms:
     any Interpreter spec            required ("String", "EmailAddress",
                                     CompoundElement[...], ...)
     <|"Interpreter" -> ..., ...|>   Association form *)
normaliseFieldSpec[field_Association] :=
  Join[
    <|"Interpreter" -> Lookup[field, "Interpreter", "String"],
      "Required"    -> TrueQ[Lookup[field, "Required", True]] &&
                         !KeyExistsQ[field, "Default"]|>,
    KeyTake[field, {"Default", "Help"}]]
normaliseFieldSpec[spec_] := normaliseFieldSpec[<|"Interpreter" -> spec|>]

normaliseQuerySpec[Rule[type_, default_]] :=
  normaliseFieldSpec[<|"Interpreter" -> type, "Default" -> default|>]
normaliseQuerySpec[spec_] := normaliseFieldSpec[spec]

normaliseBodyFieldSpec[spec_] := normaliseFieldSpec[spec]

(* -- Field outcomes ------------------------------------------------------------ *)

(* The outcome of one declared field, given its normalised spec and its input: the
   interpreted value, a Failure from Interpreter, or Missing["NoInput"] when the
   request does not supply it. An outcome is <|"Value" -> v|> to pass v to the
   handler, <|"Error" -> error|>, or absent (the caller's choice) when an optional
   field without a default is not supplied. *)
fieldError[source_String, param_, message_String] :=
  <|"source" -> source, "param" -> param, "message" -> message|>

requiredMessage["query"] = "Parameter is required";
requiredMessage["body"]  = "Field is required";

fieldOutcome[source_, name_, norm_, input_, absent_] :=
  Which[
    FailureQ[input],
      <|"Error" -> fieldError[source, name, input["Message"]]|>,
    input =!= Missing["NoInput"],
      <|"Value" -> input|>,
    norm["Required"],
      <|"Error" -> fieldError[source, name, requiredMessage[source]]|>,
    KeyExistsQ[norm, "Default"],
      <|"Value" -> norm["Default"]|>,
    True,
      absent]

(* <|name -> outcome, ...|> -> {<|name -> value, ...|>, errorList} *)
collectOutcomes[outcomes_Association] :=
  { #Value & /@ Select[outcomes, KeyExistsQ[#, "Value"] &],
    Cases[Values[outcomes], KeyValuePattern["Error" -> error_] :> error] }

(* -- Query validation ---------------------------------------------------------- *)

(* Validate and coerce all declared query params from the current request.
   Returns {coercedAssociation, errorList}. An optional parameter without a default
   that the request omits is passed as Missing["KeyAbsent", name]. *)
validateQuery[querySpec_Association] :=
  With[{queryData = Association[HTTPRequestData["Query"]]},
    collectOutcomes @ Association @ KeyValueMap[
      Function[{name, spec},
        With[{norm = normaliseQuerySpec[spec]},
          name -> fieldOutcome["query", name, norm,
            interpretQueryValue[norm["Interpreter"],
              Lookup[queryData, name, Missing["NoInput"]]],
            <|"Value" -> Missing["KeyAbsent", name]|>]]],
      querySpec]]

interpretQueryValue[_, absent : Missing["NoInput"]] := absent
interpretQueryValue[interpreter_, raw_] := Quiet[Interpreter[interpreter][raw]]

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
       RepeatingElement, etc. The field specs are interpreted together as a
       CompoundElement.
     - Any direct Interpreter spec: CompoundElement[...], RepeatingElement[...],
       a type string like "String", etc. *)
validateBody[bodySpec_] := bodyResult[bodySpec, parseBody[HTTPRequestData["Body"]]]

(* An empty body is treated as an empty Association. *)
parseBody["" | None] := <||>
parseBody[raw_] :=
  Replace[Quiet[Check[ImportString[raw, "RawJSON"], $Failed]],
    _?FailureQ -> Missing["UnparsableJSON"]]

bodyResult[_, unparsable : Missing["UnparsableJSON"]] :=
  {unparsable, {fieldError["body", Null, "Request body is not valid JSON"]}}

(* Extended Association form. Interpreter[CompoundElement[...]] returns a partial
   result where each field is its coerced value, a Failure object, or
   Missing["NoInput"] (absent from input), so all field errors are collected in one
   pass. An optional field without a default that is absent is omitted. *)
bodyResult[fields_Association, parsed_] :=
  With[{normalised = normaliseBodyFieldSpec /@ fields},
    With[{interpreted =
            Quiet[Interpreter[CompoundElement[#Interpreter & /@ normalised]][parsed]]},
      Replace[
        collectOutcomes @ Association @ KeyValueMap[
          #1 -> fieldOutcome["body", #1, #2, interpreted[#1], <||>] &,
          normalised],
        {_, errors : {__}} :> {Missing[], errors}]]]

(* Direct Interpreter spec, applied as-is; a Failure yields a single error. *)
bodyResult[spec_, parsed_] :=
  Replace[Quiet[Interpreter[spec][parsed]], {
    failure_?FailureQ :> {Missing[], {fieldError["body", Null, failure["Message"]]}},
    result_ :> {result, {}}}]

(* -- JSON responses ------------------------------------------------------------ *)

(* HTTPResponse with expr as its JSON body, or $Failed when expr has no JSON form.
   HTTPResponse takes the body first and the status in the metadata Association;
   HTTPResponse[status, body, ...] does not evaluate to a response and is served
   as a 200 text/plain dump of the unevaluated expression. *)
jsonResponse[status_Integer, expr_] :=
  With[{json = Quiet[ExportString[expr, "RawJSON"]]},
    If[StringQ[json],
      HTTPResponse[json, <|"StatusCode" -> status, "ContentType" -> "application/json"|>],
      $Failed]]

(* JSON error envelope <|"errors" -> {<|"source", "param", "message"|>, ...}|>. *)
validationErrorResponse[status_Integer, errors_List] :=
  jsonResponse[status, <|"errors" -> errors|>]

(* Generic JSON 500, shared by bad handler returns and the router built from an
   invalid route table. *)
internalErrorResponse[] :=
  jsonResponse[500, <|"error" -> "Internal Server Error"|>]

(* -- APIOperation dispatch ------------------------------------------------------ *)

(* Validates the request against the spec, then calls fn with the path params,
   the coerced query params and, when the spec has "Body", the validated body under
   "Body". Unparsable JSON gives 400, any other validation error 422. *)
dispatchOperation[APIOperation[spec_Association, fn_], pathParams_Association] :=
  With[{query = validateQuery[Lookup[spec, "Query", <||>]],
        body  = If[KeyExistsQ[spec, "Body"], validateBody[spec["Body"]], None]},
    With[{errors = Join[Last[query], If[body === None, {}, Last[body]]]},
      Which[
        MatchQ[body, {Missing["UnparsableJSON"], _}],
          validationErrorResponse[400, errors],
        errors =!= {},
          validationErrorResponse[422, errors],
        True,
          fn[Join[pathParams, First[query],
            If[body === None, <||>, <|"Body" -> First[body]|>]]]]]]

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
  Replace[jsonResponse[status, result], $Failed :> badReturnResponse[result]]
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

(* -- Method dispatch ------------------------------------------------------------ *)

(* MethodDispatch[handlers, pathParams] dispatches the current HTTP request to the
   handler matching the request method. handlers is an Association mapping HTTP
   method strings to Functions or APIOperation[spec, fn] values. pathParams is an
   Association of path parameters, already type-coerced. Returns a 405 response with
   an Allow header if the method is not handled. *)
MethodDispatch[handlers_Association, pathParams_Association] :=
  With[{method = HTTPRequestData["Method"]},
    dispatchHandler[Lookup[handlers, method, Missing["KeyAbsent", method]],
      handlers, pathParams]]

dispatchHandler[_Missing, handlers_, _] :=
  HTTPResponse["Method Not Allowed",
    <|"StatusCode"  -> 405,
      "ContentType" -> "text/plain",
      "Headers"     -> {"Allow" -> StringRiffle[Keys[handlers], ", "]}|>]
dispatchHandler[operation : APIOperation[spec_Association, _], _, pathParams_] :=
  toResponse[Lookup[spec, "Status", $defaultStatus],
    dispatchOperation[operation, pathParams]]
dispatchHandler[handler_, _, pathParams_] :=
  toResponse[$defaultStatus, handler[pathParams]]

End[]

EndPackage[]

(* Message registry and router construction. They define symbols in
   MaximilienTirard`APIRouter`Private`. *)
Get[FileNameJoin[{DirectoryName[$InputFileName], #}]] & /@
  {"Errors.wl", "Router.wl", "OpenAPI.wl"};
