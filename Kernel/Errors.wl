(* Errors.wl - Error and warning message definitions for router construction.

   Fatal errors abort construction via APIRouterError[tag, args...].
   Warnings emit a message but let construction continue via APIRouterWarn[tag, args...].

   All messages are on the APIRouter symbol so they appear as APIRouter::tag in output.
*)

(* -- Fatal errors -------------------------------------------------------------- *)

MaximilienTirard`APIRouter`APIRouter::ambiguousDynamic =
  "Multiple dynamic segments '`1`' and '`2`' found at the same path level in `3`. \
Only one wildcard segment is allowed per level.";

MaximilienTirard`APIRouter`APIRouter::invalidType =
  "Unknown type annotation '`1`' in segment '`2`'. \
Valid types: String, Integer, Number, Boolean, UUID.";

MaximilienTirard`APIRouter`APIRouter::invalidHandlerValue =
  "In '`1`', the handler for method '`2`' is not a Function or symbol. Got: `3`.";

MaximilienTirard`APIRouter`APIRouter::unknownMethod =
  "In '`1`', '`2`' is not a recognised HTTP method. \
Valid methods: GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS.";

MaximilienTirard`APIRouter`APIRouter::conflictingRoutes =
  "Routes '`1`' and '`2`' produce the same URL pattern. Remove one.";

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

MaximilienTirard`APIRouter`APIRouter::headWithoutGet =
  "Route '`1`' defines HEAD but not GET. HEAD typically shares GET logic.";

MaximilienTirard`APIRouter`APIRouter::missingDelete =
  "Route '`1`' defines GET but not DELETE. If this resource supports deletion, add a DELETE handler.";


(* -- Request-time warnings ---------------------------------------------------- *)

MaximilienTirard`APIRouter`APIRouter::badReturn =
  "The `1` handler for `2` returned `3`, which cannot be converted to a response; \
answering 500. Return an Association or List (JSON), Null (204) or an HTTPResponse.";

(* -- Helpers ------------------------------------------------------------------- *)

(* Fatal: emit message and abort router construction via Throw *)
MaximilienTirard`APIRouter`Private`APIRouterError[tag_String, args___] := (
  Message[MessageName[MaximilienTirard`APIRouter`APIRouter, tag], args];
  Throw[$Failed, MaximilienTirard`APIRouter`Private`$APIRouterError]
)

(* Non-fatal: emit message and continue *)
MaximilienTirard`APIRouter`Private`APIRouterWarn[tag_String, args___] :=
  Message[MessageName[MaximilienTirard`APIRouter`APIRouter, tag], args]

(* Internal throw tag *)
MaximilienTirard`APIRouter`Private`$APIRouterError = "APIRouterBuildError";
