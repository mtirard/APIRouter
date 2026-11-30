(* Usage.wl - Public symbols of the MaximilienTirard/APIRouter paclet and their
   usage messages. *)

PackageExported[APIRouter]
PackageExported[APIOperation]
PackageExported[APIRouterValidate]
PackageExported[OpenAPISpecification]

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
