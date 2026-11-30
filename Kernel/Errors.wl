(* Errors.wl - Error and warning message definitions for the APIRouter build step.

   Fatal errors abort the build via APIRouterError[tag, args...].
   Warnings emit a message but let the build continue via APIRouterWarn[tag, args...].

   All messages are on the APIRouter symbol so they appear as APIRouter::tag in output.
*)

(* -- Fatal errors -------------------------------------------------------------- *)

MaximilienTirard`APIRouter`APIRouter::ambiguousDynamic =
  "Multiple dynamic segments '`1`' and '`2`' found at the same path level in `3`. \
Only one wildcard segment is allowed per level.";

MaximilienTirard`APIRouter`APIRouter::invalidType =
  "Unknown type annotation '`1`' in segment '`2`'. \
Valid types: String, Integer, Number, Boolean, UUID.";

MaximilienTirard`APIRouter`APIRouter::invalidHandler =
  "Handler file '`1`' did not evaluate to an Association. Got: `2`. \
Handler files must evaluate to <|\"METHOD\" -> Function[{params}, ...]|>.";

MaximilienTirard`APIRouter`APIRouter::invalidHandlerValue =
  "In '`1`', the handler for method '`2`' is not a Function or symbol. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::unknownMethod =
  "In '`1`', '`2`' is not a recognised HTTP method. \
Valid methods: GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS.";

MaximilienTirard`APIRouter`APIRouter::conflictingRoutes =
  "Routes '`1`' and '`2`' produce the same URL pattern. Remove one.";

MaximilienTirard`APIRouter`APIRouter::sourceNotFound =
  "Source directory not found: '`1`'.";

MaximilienTirard`APIRouter`APIRouter::handlerLoadFailed =
  "Failed to load handler file '`1`': `2`.";

MaximilienTirard`APIRouter`APIRouter::invalidOperationSpec =
  "In '`1`', the APIOperation spec for method '`2`' is not an Association. \
Got: `3`. APIOperation spec must be <|\"Query\" -> ..., \"Body\" -> ...|>.";

MaximilienTirard`APIRouter`APIRouter::invalidQuerySpec =
  "In '`1`', the \"Query\" spec for method '`2`' is not an Association. \
Got: `3`. \"Query\" must be <|paramName -> paramSpec, ...|>.";

MaximilienTirard`APIRouter`APIRouter::reservedParamName =
  "In '`1`', query param '`2`' for method '`3`' uses reserved name \"Body\". \
Choose a different name to avoid shadowing the body slot.";

(* -- Warnings ------------------------------------------------------------------ *)

MaximilienTirard`APIRouter`APIRouter::emptyHandlers =
  "Handler file '`1`' evaluated to an empty Association. No HTTP methods are defined.";

MaximilienTirard`APIRouter`APIRouter::headWithoutGet =
  "Route '`1`' defines HEAD but not GET. HEAD typically shares GET logic.";

MaximilienTirard`APIRouter`APIRouter::missingDelete =
  "Route '`1`' defines GET but not DELETE. If this resource supports deletion, add a DELETE handler.";


(* -- Helpers ------------------------------------------------------------------- *)

(* Fatal: emit message and abort build via Throw *)
MaximilienTirard`APIRouter`Private`APIRouterError[tag_String, args___] := (
  Message[MessageName[MaximilienTirard`APIRouter`APIRouter, tag], args];
  Throw[$Failed, MaximilienTirard`APIRouter`Private`$APIRouterError]
)

(* Non-fatal: emit message and continue *)
MaximilienTirard`APIRouter`Private`APIRouterWarn[tag_String, args___] :=
  Message[MessageName[MaximilienTirard`APIRouter`APIRouter, tag], args]

(* Internal throw tag *)
MaximilienTirard`APIRouter`Private`$APIRouterError = "APIRouterBuildError";
