(* OpenAPI.wl - OpenAPISpecification[routes, info]: an OpenAPI 3.1 document, as an
   Association, built from the same route table APIRouter consumes.

   Reuses the router IR (flattenRoutes in Router.wl): one path item per route
   entry. *)

Begin["MaximilienTirard`APIRouter`Private`"]

(* -- Document ------------------------------------------------------------------ *)

OpenAPISpecification[routes_List, info_Association] :=
  <|"openapi" -> "3.1.0",
    "info"    -> info,
    "paths"   -> Association[pathItemRule /@ flattenRoutes[routes]]|>

(* -- Path item ----------------------------------------------------------------- *)

(* One operation per handled method, keyed by the lower-case method name. *)
pathItemRule[entry_Association] :=
  openAPIPath[entry["Segments"]] ->
    KeyMap[ToLowerCase,
      operationObject[entry["Segments"], #] & /@ entry["Handlers"]]

(* -- Operation ----------------------------------------------------------------- *)

(* An operation is assembled from independent fields, each computed from the path
   segments and the handler's APIOperation spec (<||> for a plain handler). A field
   function returns an Association of operation keys, empty to omit them. *)
operationObject[segments_List, handler_] :=
  With[{spec = operationSpec[handler]},
    Join[
      metadataField[spec],
      parametersField[segments, spec]]]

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

parametersField[segments_List, spec_Association] :=
  With[{params = pathParameters[segments, spec]},
    If[params === {}, <||>, <|"parameters" -> params|>]]

(* Path parameters in path order. The spec's "Path" key, <|param -> description|>,
   adds descriptions. *)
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

(* OpenAPI path template: {param} without the type annotation.
     {{"literal","users"}, {"dynamic","id","Integer"}}  ->  "/users/{id}" *)
openAPISegment[{"literal", lit_String}] := lit
openAPISegment[{"dynamic", name_String, _String}] := "{" <> name <> "}"

openAPIPath[segments_List] := "/" <> StringRiffle[openAPISegment /@ segments, "/"]

End[]
