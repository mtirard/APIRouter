(* OpenAPI.wl - OpenAPISpecification[routes, info]: an OpenAPI 3.1 document, as an
   Association, built from the same route table APIRouter consumes.

   Reuses the router IR (flattenRoutes in Router.wl): one path item per route
   entry. Malformed route table items (invalidRoute markers) are skipped; use
   APIRouterValidate to report them. *)

Begin["MaximilienTirard`APIRouter`Private`"]

(* -- Document ------------------------------------------------------------------ *)

OpenAPISpecification[routes_, info_Association] :=
  <|"openapi" -> "3.1.0",
    "info"    -> info,
    "paths"   -> Association[pathItemRule /@ Cases[flattenRoutes[routes], _Association]]|>

(* -- Path item ----------------------------------------------------------------- *)

(* One operation per handled method, keyed by the lower-case method name. *)
pathItemRule[entry_Association] :=
  openAPIPath[entry["Segments"]] ->
    Association[KeyValueMap[
      ToLowerCase[#1] ->
        warnUnmapped[entry["Path"], #1, operationObject[entry["Segments"], #2]] &,
      entry["Handlers"]]]

(* Interpreter types without a JSON Schema mapping are Sown with tag
   "unmappedInterpreter" while the operation is built; each one issues an
   APIRouter::unmappedInterpreter warning naming the route and method. *)
SetAttributes[warnUnmapped, HoldRest];
warnUnmapped[path_String, method_String, operation_] :=
  With[{reaped = Reap[operation, "unmappedInterpreter"]},
    Scan[APIRouterWarn["unmappedInterpreter", path, method, #] &,
      DeleteDuplicates[Catenate[Last[reaped]]]];
    First[reaped]]

(* -- Operation ----------------------------------------------------------------- *)

(* An operation is assembled from independent fields, each computed from the path
   segments and the handler's APIOperation spec (<||> for a plain handler). A field
   function returns an Association of operation keys, empty to omit them. *)
operationObject[segments_List, handler_] :=
  With[{spec = operationSpec[handler]},
    Join[
      metadataField[spec],
      parametersField[segments, spec],
      requestBodyField[spec],
      responsesField[spec]]]

operationSpec[APIOperation[spec_Association, _]] := spec
operationSpec[_] := <||>

(* -- Metadata ------------------------------------------------------------------ *)

(* Documentation-only APIOperation spec keys and the operation keys they map to.
   The router does not read them when serving requests. *)
$metadataKeys = <|
  "Summary"     -> "summary",
  "Description" -> "description",
  "Tags"        -> "tags",
  "OperationId" -> "operationId"|>;

metadataField[spec_Association] :=
  KeyMap[$metadataKeys, KeyTake[spec, Keys[$metadataKeys]]]

(* -- Parameters ---------------------------------------------------------------- *)

(* Path parameters in path order, then query parameters in spec order. *)
parametersField[segments_List, spec_Association] :=
  With[{params = Join[pathParameters[segments, spec], queryParameters[spec]]},
    If[params === {}, <||>, <|"parameters" -> params|>]]

(* The spec's "Path" key, <|param -> description|>, adds descriptions. *)
pathParameters[segments_List, spec_Association] :=
  With[{descriptions = Lookup[spec, "Path", <||>]},
    Cases[segments, {"dynamic", name_, type_} :>
      Join[
        <|"name"     -> name,
          "in"       -> "path",
          "required" -> True|>,
        DeleteMissing[<|"description" -> Lookup[descriptions, name, Missing[]]|>],
        <|"schema"   -> pathTypeSchema[type]|>]]]

(* JSON Schema for each path type in the router's type table. *)
pathTypeSchema["String"]  := <|"type" -> "string"|>
pathTypeSchema["Integer"] := <|"type" -> "integer"|>
pathTypeSchema["Number"]  := <|"type" -> "number"|>
pathTypeSchema["Boolean"] := <|"type" -> "boolean"|>
pathTypeSchema["UUID"]    := <|"type" -> "string", "format" -> "uuid"|>

(* Query parameters from the "Query" spec, in any of its forms (see
   normaliseQuerySpec). A parameter with a default is optional, as at request time;
   "Help" becomes the description. *)
queryParameters[spec_Association] :=
  KeyValueMap[queryParameter[#1, normaliseQuerySpec[#2]] &, Lookup[spec, "Query", <||>]]

queryParameter[name_, query_Association] :=
  Join[
    <|"name"     -> name,
      "in"       -> "query",
      "required" -> TrueQ[Lookup[query, "Required", True]] &&
                      !KeyExistsQ[query, "Default"]|>,
    KeyTake[KeyMap[Replace["Help" -> "description"], query], {"description"}],
    <|"schema"   -> withDefault[interpreterSchema[query["Interpreter"]], query]|>]

withDefault[schema_Association, fieldSpec_Association] :=
  Join[schema, KeyTake[KeyMap[Replace["Default" -> "default"], fieldSpec], {"default"}]]

(* -- Interpreter specs -> JSON Schema ------------------------------------------ *)

(* The mapped subset of Interpreter types. Restricted adds minimum/maximum (a range
   {min, max}, infinite bounds omitted) or enum (an enumeration {{v1, v2, ...}}).
   Any other Interpreter spec becomes a permissive schema with the WL interpreter
   in its description, and is Sown for warnUnmapped to report. *)
interpreterSchema["String"]       := <|"type" -> "string"|>
interpreterSchema["Integer"]      := <|"type" -> "integer"|>
interpreterSchema["Number"]       := <|"type" -> "number"|>
interpreterSchema["Boolean"]      := <|"type" -> "boolean"|>
interpreterSchema["EmailAddress"] := <|"type" -> "string", "format" -> "email"|>

interpreterSchema[Restricted[type_, {values_List}]] :=
  Append[interpreterSchema[type], "enum" -> values]
interpreterSchema[Restricted[type_, {min_, max_, ___}]] :=
  Join[interpreterSchema[type],
    Select[<|"minimum" -> min, "maximum" -> max|>, NumericQ]]
interpreterSchema[Restricted[type_, ___]] := interpreterSchema[type]

(* Fields of a direct CompoundElement are not required: Interpreter passes absent
   fields through as Missing["NoInput"]. *)
interpreterSchema[CompoundElement[fields_Association]] :=
  <|"type" -> "object", "properties" -> Map[interpreterSchema, fields]|>

interpreterSchema[RepeatingElement[item_, bounds___]] :=
  Join[<|"type" -> "array", "items" -> interpreterSchema[item]|>, itemBounds[bounds]]

itemBounds[] := <||>
itemBounds[max_Integer] := <|"maxItems" -> max|>
itemBounds[{min_, max_}] :=
  Select[<|"minItems" -> min, "maxItems" -> max|>, IntegerQ]
itemBounds[___] := <||>

interpreterSchema[other_] :=
  With[{name = If[StringQ[other], other, ToString[other, InputForm]]},
    Sow[name, "unmappedInterpreter"];
    <|"description" -> "Wolfram Language Interpreter type: " <> name|>]

(* -- Body specs ---------------------------------------------------------------- *)

(* A body spec ("Body", or a "Responses" value) is either a plain Association of
   field specs, or a direct Interpreter spec. In the plain form a field is required
   unless it has "Required" -> False or a "Default", as at request time. *)
bodySchema[fields_Association] :=
  With[{norms = normaliseBodyFieldSpec /@ fields},
    With[{required = Keys[Select[norms, #[[2]] && !#[[3]] &]]},
      Join[
        <|"type" -> "object",
          "properties" -> Map[bodyFieldSchema, fields]|>,
        If[required === {}, <||>, <|"required" -> required|>]]]]
bodySchema[spec_] := interpreterSchema[spec]

bodyFieldSchema[field_Association] :=
  Join[
    interpreterSchema[Lookup[field, "Interpreter", "String"]],
    KeyTake[KeyMap[Replace[{"Help" -> "description", "Default" -> "default"}], field],
      {"description", "default"}]]
bodyFieldSchema[spec_] := interpreterSchema[spec]

jsonContent[schema_Association] :=
  <|"content" -> <|"application/json" -> <|"schema" -> schema|>|>|>

requestBodyField[spec_Association] :=
  If[KeyExistsQ[spec, "Body"],
    <|"requestBody" -> Join[<|"required" -> True|>, jsonContent[bodySchema[spec["Body"]]]]|>,
    <||>]

(* -- Responses ----------------------------------------------------------------- *)

(* Responses, sorted by status code:
   - the success response at "Status" (default 200). Without an explicit "Status",
     a 2xx entry in "Responses" replaces the default 200.
   - "Responses" -> <|status -> bodySpec|> entries; Null or None means no body.
     Documentation only: the router does not check outgoing bodies.
   - the router's own responses: 422 with the errors envelope for operations with
     "Query" or "Body", 400 for "Body" (unparsable JSON), and 405 for every
     operation (method not handled on this path). *)
responsesField[spec_Association] :=
  With[{declared = KeyMap[ToString, Lookup[spec, "Responses", <||>]]},
    <|"responses" -> KeySortBy[
      Join[
        successResponse[spec, declared],
        Association[KeyValueMap[#1 -> responseObject[#1, #2] &, declared]],
        routerResponses[spec]],
      ToExpression]|>]

successResponse[spec_Association, declared_Association] :=
  Which[
    KeyExistsQ[spec, "Status"],
      With[{code = ToString[spec["Status"]]},
        <|code -> responseObject[code, Null]|>],
    AnyTrue[Keys[declared], StringStartsQ["2"]],
      <||>,
    True,
      <|"200" -> responseObject["200", Null]|>]

responseObject[code_String, body_] :=
  Join[
    <|"description" -> statusDescription[code]|>,
    If[MatchQ[body, Null | None], <||>, jsonContent[bodySchema[body]]]]

statusDescription[code_String] :=
  Replace[
    Quiet[HTTPResponse["", <|"StatusCode" -> ToExpression[code]|>]["StatusCodeDescription"]],
    Except[_String] -> "Response"]

$errorsEnvelopeSchema = <|
  "type" -> "object",
  "properties" -> <|"errors" -> <|
    "type" -> "array",
    "items" -> <|"type" -> "object",
      "properties" -> <|
        "source"  -> <|"type" -> "string", "enum" -> {"query", "body"}|>,
        "param"   -> <|"type" -> {"string", "null"}|>,
        "message" -> <|"type" -> "string"|>|>,
      "required" -> {"source", "param", "message"}|>|>|>,
  "required" -> {"errors"}|>;

routerResponses[spec_Association] :=
  Join[
    If[KeyExistsQ[spec, "Body"],
      <|"400" -> Join[<|"description" -> "Request body is not valid JSON"|>,
        jsonContent[$errorsEnvelopeSchema]]|>,
      <||>],
    If[KeyExistsQ[spec, "Query"] || KeyExistsQ[spec, "Body"],
      <|"422" -> Join[<|"description" -> "Validation failed"|>,
        jsonContent[$errorsEnvelopeSchema]]|>,
      <||>],
    <|"405" -> <|"description" -> "Method Not Allowed",
      "content" -> <|"text/plain" -> <|"schema" -> <|"type" -> "string"|>|>|>|>|>]

(* -- Paths --------------------------------------------------------------------- *)

(* OpenAPI path template: {param} without the type annotation.
     {{"literal","users"}, {"dynamic","id","Integer"}}  ->  "/users/{id}" *)
openAPISegment[{"literal", lit_String}] := lit
openAPISegment[{"dynamic", name_String, _String}] := "{" <> name <> "}"

openAPIPath[segments_List] := "/" <> StringRiffle[openAPISegment /@ segments, "/"]

End[]
