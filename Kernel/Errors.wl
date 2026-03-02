(* Errors.wl - Error and warning message definitions for the Herald build step.

   Fatal errors abort the build via HeraldError[tag, args...].
   Warnings emit a message but let the build continue via HeraldWarn[tag, args...].

   All messages are on the Herald symbol so they appear as Herald::tag in output.
*)

(* -- Fatal errors -------------------------------------------------------------- *)

Herald::ambiguousDynamic =
  "Multiple dynamic segments '`1`' and '`2`' found at the same path level in `3`. \
Only one wildcard segment is allowed per level.";

Herald::invalidType =
  "Unknown type annotation '`1`' in segment '`2`'. \
Valid types: String, Integer, Number, Boolean, UUID.";

Herald::invalidHandler =
  "Handler file '`1`' did not evaluate to an Association. Got: `2`. \
Handler files must evaluate to <|\"METHOD\" -> Function[{params}, ...]|>.";

Herald::invalidHandlerValue =
  "In '`1`', the handler for method '`2`' is not a Function or symbol. Got: `3`.";

Herald::unknownMethod =
  "In '`1`', '`2`' is not a recognised HTTP method. \
Valid methods: GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS.";

Herald::conflictingRoutes =
  "Routes '`1`' and '`2`' produce the same URL pattern. Remove one.";

Herald::sourceNotFound =
  "Source directory not found: '`1`'.";

Herald::handlerLoadFailed =
  "Failed to load handler file '`1`': `2`.";

Herald::invalidEndpointSpec =
  "In '`1`', the Endpoint spec for method '`2`' is not an Association. \
Got: `3`. Endpoint spec must be <|\"Query\" -> ..., \"Body\" -> ...|>.";

Herald::invalidQuerySpec =
  "In '`1`', the \"Query\" spec for method '`2`' is not an Association. \
Got: `3`. \"Query\" must be <|paramName -> paramSpec, ...|>.";

Herald::reservedParamName =
  "In '`1`', query param '`2`' for method '`3`' uses reserved name \"Body\". \
Choose a different name to avoid shadowing the body slot.";

(* -- Warnings ------------------------------------------------------------------ *)

Herald::emptyHandlers =
  "Handler file '`1`' evaluated to an empty Association. No HTTP methods are defined.";

Herald::headWithoutGet =
  "Route '`1`' defines HEAD but not GET. HEAD typically shares GET logic.";

Herald::missingDelete =
  "Route '`1`' defines GET but not DELETE. If this resource supports deletion, add a DELETE handler.";


(* -- Helpers ------------------------------------------------------------------- *)

(* Fatal: emit message and abort build via Throw *)
Herald`Private`HeraldError[tag_String, args___] := (
  Message[MessageName[Herald, tag], args];
  Throw[$Failed, Herald`Private`$HeraldError]
)

(* Non-fatal: emit message and continue *)
Herald`Private`HeraldWarn[tag_String, args___] :=
  Message[MessageName[Herald, tag], args]

(* Internal throw tag *)
Herald`Private`$HeraldError = "HeraldBuildError";
