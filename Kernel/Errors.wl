(* Errors.wl - Message registry for router construction.

   Every route-table problem is a message on the APIRouter symbol (APIRouter::tag).
   APIRouterValidate returns each problem as Failure[tag, ...] whose message is the
   APIRouter::tag template; APIRouter issues the same message through APIRouterWarn
   and then serves the 500 fallback router.

   Helpers:
     APIRouterError[tag, args...]  issue the message and Throw to $APIRouterError
     APIRouterWarn[tag, args...]   issue the message and continue
*)

(* -- Route-table problems ------------------------------------------------------ *)

MaximilienTirard`APIRouter`APIRouter::invalidRoute =
  "Route table entry `1` is not a rule \"/path\" -> <|method -> handler, ...|>.";

MaximilienTirard`APIRouter`APIRouter::duplicatePath =
  "Route '`1`' has the same path as route '`2`'. Remove one or merge their handlers.";

MaximilienTirard`APIRouter`APIRouter::ambiguousDynamic =
  "Route '`1`' uses dynamic segment '{`2`}' where route '`3`' uses '{`4`}' at the \
same level. Sibling paths must use one dynamic segment name per level, and paths \
that differ only in dynamic segment types are ambiguous.";

MaximilienTirard`APIRouter`APIRouter::invalidType =
  "In route '`1`', segment '`2`' has unknown type '`3`'. \
Valid types: String, Integer, Number, Boolean, UUID.";

MaximilienTirard`APIRouter`APIRouter::unknownMethod =
  "In route '`1`', `2` is not a recognised HTTP method. \
Valid methods: GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS.";

MaximilienTirard`APIRouter`APIRouter::invalidHandler =
  "In route '`1`', the handler for method `2` is not a Function, a user-defined \
symbol or APIOperation[spec, handler]. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::invalidOperationSpec =
  "In route '`1`', the APIOperation spec for method `2` is not an Association. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::unknownOperationKey =
  "In route '`1`', the APIOperation spec for method `2` has unknown key(s) `3`. \
Valid keys: Query, Body, Status, Summary, Description, Tags, OperationId, Path, Responses.";

MaximilienTirard`APIRouter`APIRouter::invalidQuerySpec =
  "In route '`1`', the \"Query\" spec for method `2` is not an Association \
<|paramName -> paramSpec, ...|>. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::invalidQueryParamSpec =
  "In route '`1`', query parameter \"`3`\" for method `2` has spec `4`, which is not \
type, type -> default or <|\"Interpreter\" -> type, \"Required\" -> True|False, \
\"Default\" -> value, \"Help\" -> text|>, with type an Interpreter type or Restricted[type, ...].";

MaximilienTirard`APIRouter`APIRouter::invalidBodySpec =
  "In route '`1`', the \"Body\" spec for method `2` is neither an Association of field \
specs nor an Interpreter spec. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::invalidResponsesSpec =
  "In route '`1`', the \"Responses\" spec for method `2` is not an Association of \
status code (an integer from 100 to 599) -> body spec, Null or None. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::reservedParamName =
  "In route '`1`', method `2` declares query parameter \"Body\", which is reserved \
for the validated request body. Choose a different name.";

MaximilienTirard`APIRouter`APIRouter::invalidStatus =
  "In route '`1`', the \"Status\" for method `2` is not an HTTP status code \
(an integer from 100 to 599). Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::invalidRouter =
  "The route table has `1` problem(s), listed above. \
Every request will be answered with HTTP 500.";

MaximilienTirard`APIRouter`APIRouter::uncaughtThrow =
  "Building the router Threw `1` with tag `2`, which APIRouter does not handle. \
Every request will be answered with HTTP 500.";

(* -- Request-time warnings ---------------------------------------------------- *)

MaximilienTirard`APIRouter`APIRouter::badReturn =
  "The `1` handler for `2` returned `3`, which cannot be converted to a response; \
answering 500. Return an Association or List (JSON), Null (204) or an HTTPResponse.";

(* -- OpenAPI generation warnings ---------------------------------------------- *)

MaximilienTirard`APIRouter`APIRouter::unmappedInterpreter =
  "In route '`1`', method `2` uses Interpreter type `3`, which has no JSON Schema \
mapping. The OpenAPI document gives it the permissive schema {} with the type in its \
description. Mapped types: String, Integer, Number, Boolean, EmailAddress, Restricted, \
CompoundElement, RepeatingElement.";

(* -- Helpers ------------------------------------------------------------------- *)

(* Fatal: issue the message and abort router construction via Throw *)
MaximilienTirard`APIRouter`Private`APIRouterError[tag_String, args___] := (
  Message[MessageName[MaximilienTirard`APIRouter`APIRouter, tag], args];
  Throw[$Failed, MaximilienTirard`APIRouter`Private`$APIRouterError]
)

(* Non-fatal: issue the message and continue *)
MaximilienTirard`APIRouter`Private`APIRouterWarn[tag_String, args___] :=
  Message[MessageName[MaximilienTirard`APIRouter`APIRouter, tag], args]

(* Internal throw tag *)
MaximilienTirard`APIRouter`Private`$APIRouterError = "APIRouterBuildError";
