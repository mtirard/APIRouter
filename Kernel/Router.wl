(* Router.wl - Builds the URLDispatcher returned by APIRouter[routes].

   Pipeline, one function per step:
     flattenRoutes      route table  -> list of route items (the IR)
     validateRouteItems route items  -> route entries (rejects invalid tables)
     sortEntries        entries      -> entries in matching order
     entryRule          entry        -> RuleDelayed[pattern, dispatch]

   IR: a flat list of route items. A route item is either a route entry, one per
   leaf route, an Association
     <|"Path"     -> "/users/{id:Integer}",
       "Segments" -> {{"literal", "users"}, {"dynamic", "id", "Integer"}},
       "Handlers" -> <|"GET" -> ..., "DELETE" -> ...|>|>
   or an invalidRoute[path, item] marker for a table item that is not a route rule.
   routeItemFailures checks the IR; APIRouterValidate returns its Failures.

   The dispatcher is built as an expression: the evaluated handler Association is
   injected into the held right side of each rule with With. No code strings.
*)

Begin["MaximilienTirard`APIRouter`Private`"]

(* -- Path types ---------------------------------------------------------------- *)

(* Each path type of {param:Type}:
     "Pattern"  string pattern matching one segment value
     "Coerce"   function from the matched string to the handler's value
     "Schema"   JSON Schema of the OpenAPI path parameter *)
hexRun[n_Integer] := Repeated[HexadecimalCharacter, {n}]

$pathTypes = <|
  "String"  -> <|
    "Pattern" -> Except["/"]..,
    "Coerce"  -> Identity,
    "Schema"  -> <|"type" -> "string"|>|>,
  "Integer" -> <|
    "Pattern" -> DigitCharacter..,
    "Coerce"  -> FromDigits,
    "Schema"  -> <|"type" -> "integer"|>|>,
  "Number"  -> <|
    "Pattern" -> ("-" | "") ~~ DigitCharacter.. ~~ ("" | ("." ~~ DigitCharacter..)),
    "Coerce"  -> ToExpression,
    "Schema"  -> <|"type" -> "number"|>|>,
  "Boolean" -> <|
    "Pattern" -> "true" | "false",
    "Coerce"  -> Function[# === "true"],
    "Schema"  -> <|"type" -> "boolean"|>|>,
  "UUID"    -> <|
    "Pattern" -> hexRun[8] ~~ "-" ~~ hexRun[4] ~~ "-" ~~ hexRun[4] ~~ "-" ~~
                   hexRun[4] ~~ "-" ~~ hexRun[12],
    "Coerce"  -> Identity,
    "Schema"  -> <|"type" -> "string", "format" -> "uuid"|>|>|>;

$ValidTypes = Keys[$pathTypes];

typePattern[type_String]   := $pathTypes[type, "Pattern"]
pathTypeSchema[type_String] := $pathTypes[type, "Schema"]

(* Coerce a matched segment string to its declared type. Only evaluates on strings,
   so it stays inert inside the generated rule until the pattern has matched. *)
coerceParam[type_String, s_String] := $pathTypes[type, "Coerce"][s]

(* -- Path string parsing ------------------------------------------------------- *)

(* Parse a path string into a list of segment descriptors:
     {"literal", "users"}
     {"dynamic", "id", "String"}     from {id}
     {"dynamic", "id", "Integer"}    from {id:Integer}

   parsePathString["/users/{id:Integer}/posts/{slug}"]
   -> {{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"},
       {"dynamic","slug","String"}} *)
$paramName = LetterCharacter ~~ (LetterCharacter | DigitCharacter)...;

parseSegment[seg_String] :=
  Replace[
    StringCases[seg, {
      StartOfString ~~ "{" ~~ name : $paramName ~~ ":" ~~ type : LetterCharacter.. ~~ "}" ~~
        EndOfString :> {"dynamic", name, type},
      StartOfString ~~ "{" ~~ name : $paramName ~~ "}" ~~ EndOfString :>
        {"dynamic", name, "String"}}],
    {{parsed_, ___} :> parsed, {} :> {"literal", seg}}]

parsePathString[path_String] := parseSegment /@ StringSplit[path, "/"]

(* -- Flatten: route table -> IR ------------------------------------------------ *)

routeEntry[path_String, handlers_Association] :=
  <|"Path" -> path, "Segments" -> parsePathString[path], "Handlers" -> handlers|>

(* A rule whose right side is a List mounts those child routes under its path:
   child paths are appended to the prefix, at any depth, and a child path "" maps
   to the prefix itself.
     {"/users" -> {"" -> h1, "/{id}" -> h2}}  ->  entries for "/users" and "/users/{id}" *)
flattenRoutes[routes_List] := flattenRoutes["", routes]
flattenRoutes[routes_] := {invalidRoute[Missing["NotApplicable"], routes]}

flattenRoutes[prefix_String, routes_List] :=
  Catenate[flattenRoute[prefix, #] & /@ routes]

flattenRoute[prefix_String, (Rule | RuleDelayed)[path_String, children_List]] :=
  flattenRoutes[prefix <> path, children]
flattenRoute[prefix_String, (Rule | RuleDelayed)[path_String, handlers_Association]] :=
  {routeEntry[prefix <> path, handlers]}

(* Anything else is kept as invalidRoute[path, item] for validation to report. *)
flattenRoute[prefix_String, item : (Rule | RuleDelayed)[path_String, _]] :=
  {invalidRoute[prefix <> path, item]}
flattenRoute[prefix_String, item_] :=
  {invalidRoute[prefix, item]}

(* -- Validate ------------------------------------------------------------------ *)

(* Route-table checks run here, before any rule is generated: typePattern and the
   method dispatch only accept what these checks let through.

   Each problem is Failure[tag, <|"MessageTemplate" :> APIRouter::tag,
   "MessageParameters" -> {...}, "Path" -> path, ("Method" -> method)|>]. *)

routeFailure[tag_String, meta_Association, params_List] :=
  Failure[tag, Join[
    <|"MessageTemplate"   :> MessageName[APIRouter, tag],
      "MessageParameters" -> params|>,
    meta]]

(* -- Per-entry checks: path types *)

typeFailures[entry_Association] :=
  Cases[entry["Segments"],
    {"dynamic", name_, type_} /; !MemberQ[$ValidTypes, type] :>
      routeFailure["invalidType", <|"Path" -> entry["Path"]|>,
        {entry["Path"], "{" <> name <> ":" <> type <> "}", type,
          StringRiffle[$ValidTypes, ", "]}]]

(* -- Per-entry checks: methods *)

methodFailures[entry_Association] :=
  KeyValueMap[
    Function[{method, handler},
      If[MemberQ[$ValidMethods, method],
        handlerFailures[entry["Path"], method, handler],
        {routeFailure["unknownMethod", <|"Path" -> entry["Path"], "Method" -> method|>,
          {entry["Path"], method, StringRiffle[$ValidMethods, ", "]}]}]],
    entry["Handlers"]] // Apply[Join]

(* -- Per-entry checks: handlers *)

(* A Function or a user-defined symbol. System` symbols such as Null, None or True
   are values, not handlers. *)
$handlerPattern = _Function | (s_Symbol /; Context[s] =!= "System`");

handlerFailures[_, _, $handlerPattern] := {}
handlerFailures[path_, method_, APIOperation[spec_, $handlerPattern]] :=
  operationSpecFailures[path, method, spec]
handlerFailures[path_, method_, handler_] :=
  {routeFailure["invalidHandler", <|"Path" -> path, "Method" -> method|>,
    {path, method, handler}]}

(* -- Per-entry checks: APIOperation specs.
   "Query", "Body" and "Status" are used at request time; the rest are
   documentation metadata. *)

$operationKeys = {"Query", "Body", "Status",
  "Summary", "Description", "Tags", "OperationId", "Path", "Responses"};

operationSpecFailures[path_, method_, spec_Association] :=
  With[{meta = <|"Path" -> path, "Method" -> method|>,
        unknown = Complement[Keys[spec], $operationKeys]},
    Join[
      If[unknown === {}, {},
        {routeFailure["unknownOperationKey", meta,
          {path, method, unknown, StringRiffle[$operationKeys, ", "]}]}],
      querySpecFailures[meta, Lookup[spec, "Query", <||>]],
      bodySpecFailures[meta, Lookup[spec, "Body", <||>]],
      responsesFailures[meta, Lookup[spec, "Responses", <||>]],
      statusFailures[meta, Lookup[spec, "Status", $defaultStatus]]]]
operationSpecFailures[path_, method_, spec_] :=
  {routeFailure["invalidOperationSpec", <|"Path" -> path, "Method" -> method|>,
    {path, method, spec}]}

(* Interpreter specs accepted in "Query", "Body" and "Responses": a type name known
   to Interpreter ($InterpreterTypes), Restricted[spec, restriction, ...],
   CompoundElement of an Association or List of specs, RepeatingElement[spec, ...],
   DelimitedSequence[spec, ...] and alternatives spec1 | spec2. *)
interpreterSpecQ[type_String] := MemberQ[$InterpreterTypes, type]
interpreterSpecQ[Restricted[type_, __]] := interpreterSpecQ[type]
interpreterSpecQ[CompoundElement[fields : (_Association | _List)]] :=
  AllTrue[fields, interpreterSpecQ]
interpreterSpecQ[(RepeatingElement | DelimitedSequence)[item_, ___]] :=
  interpreterSpecQ[item]
interpreterSpecQ[alternatives_Alternatives] :=
  AllTrue[List @@ alternatives, interpreterSpecQ]
interpreterSpecQ[_] := False

(* A field spec in the Association form: an optional Interpreter spec (default
   "String"), "Required" True or False, a "Default" and a "Help" description. *)
$fieldSpecKeys = {"Interpreter", "Required", "Default", "Help"};

fieldAssociationQ[field_Association] :=
  SubsetQ[$fieldSpecKeys, Keys[field]] &&
    interpreterSpecQ[Lookup[field, "Interpreter", "String"]] &&
    BooleanQ[Lookup[field, "Required", True]]
fieldAssociationQ[_] := False

(* Query parameter spec forms: type, type -> default, or the Association form. *)
queryParamSpecQ[field_Association] := fieldAssociationQ[field]
queryParamSpecQ[type_ -> _] := interpreterSpecQ[type]
queryParamSpecQ[type_] := interpreterSpecQ[type]

querySpecFailures[meta_, query_Association] :=
  Join[
    If[KeyExistsQ[query, "Body"],
      {routeFailure["reservedParamName", meta, {meta["Path"], meta["Method"]}]},
      {}],
    KeyValueMap[
      routeFailure["invalidQueryParamSpec", meta,
        {meta["Path"], meta["Method"], #1, #2}] &,
      Select[query, !queryParamSpecQ[#] &]]]
querySpecFailures[meta_, query_] :=
  {routeFailure["invalidQuerySpec", meta, {meta["Path"], meta["Method"], query}]}

(* Body spec forms: an Association of field specs (each an Interpreter spec or the
   Association form), or a direct Interpreter spec. "Responses" values use the same
   forms. *)
bodySpecQ[fields_Association] :=
  AllTrue[fields, Function[field, fieldAssociationQ[field] || interpreterSpecQ[field]]]
bodySpecQ[spec_] := interpreterSpecQ[spec]

bodySpecFailures[meta_, body_] :=
  If[bodySpecQ[body], {},
    {routeFailure["invalidBodySpec", meta, {meta["Path"], meta["Method"], body}]}]

(* "Responses": an Association of status code -> body spec, Null or None for a
   response without a body. *)
responsesSpecQ[responses_Association] :=
  AllTrue[Keys[responses], statusCodeQ] &&
    AllTrue[responses, MatchQ[#, Null | None] || bodySpecQ[#] &]
responsesSpecQ[_] := False

responsesFailures[meta_, responses_] :=
  If[responsesSpecQ[responses], {},
    {routeFailure["invalidResponsesSpec", meta,
      {meta["Path"], meta["Method"], responses}]}]

statusCodeQ[status_] := IntegerQ[status] && 100 <= status <= 599

statusFailures[meta_, status_] :=
  If[statusCodeQ[status], {},
    {routeFailure["invalidStatus", meta, {meta["Path"], meta["Method"], status}]}]

(* -- Cross-route checks: duplicate paths.
   Paths are compared by parsed segments, so "/users/{id}" and "/users/{id:String}"
   are the same path. Every repeat after the first is a Failure. *)

duplicateFailures[entries_List] :=
  Join @@ Map[
    Function[group,
      routeFailure["duplicatePath",
          <|"Path" -> #["Path"], "ConflictsWith" -> First[group]["Path"]|>,
          {#["Path"], First[group]["Path"]}] & /@ Rest[group]],
    Values[GroupBy[entries, #["Segments"] &]]]

(* -- Cross-route checks: dynamic segment names.
   Among paths sharing the same segments up to a level, all dynamic segments at that
   level must have the same name. The first name used at a level is the reference;
   the first path using each other name is a Failure. *)

dynamicUses[entry_Association] :=
  Cases[MapIndexed[{#1, First[#2]} &, entry["Segments"]],
    {{"dynamic", name_, _}, level_} :>
      <|"Prefix" -> Take[entry["Segments"], level - 1],
        "Name"   -> name,
        "Path"   -> entry["Path"]|>]

ambiguousNameFailures[entries_List] :=
  Join @@ Map[
    Function[uses,
      With[{ref = First[uses]},
        routeFailure["ambiguousDynamic",
            <|"Path" -> #Path, "ConflictsWith" -> ref["Path"]|>,
            {#Path, #Name, ref["Path"], ref["Name"]}] & /@
          DeleteDuplicatesBy[Select[uses, #Name =!= ref["Name"] &], #Name &]]],
    Values[GroupBy[Join @@ Map[dynamicUses, entries], #Prefix &]]]

(* -- Cross-route checks: dynamic segment types.
   Paths that differ only in the types of their dynamic segments, such as
   "/x/{id:Integer}" and "/x/{id}", sort level with each other, so the order they
   were listed in would decide which one matches. The first path of each such group
   is the reference; every other distinct path is a Failure naming the first
   dynamic segment where the two differ. *)

untypedSegments[entry_Association] :=
  Replace[entry["Segments"], {"dynamic", name_, _} :> {"dynamic", name}, {1}]

dynamicLabel[{"dynamic", name_String, "String"}] := name
dynamicLabel[{"dynamic", name_String, type_String}] := name <> ":" <> type

firstTypeDifference[a_Association, b_Association] :=
  First[Select[Transpose[{a["Segments"], b["Segments"]}], Apply[UnsameQ]]]

ambiguousTypeFailures[entries_List] :=
  Join @@ Map[
    Function[group,
      With[{ref = First[group]},
        With[{diff = firstTypeDifference[#, ref]},
          routeFailure["ambiguousDynamic",
            <|"Path" -> #Path, "ConflictsWith" -> ref["Path"]|>,
            {#Path, dynamicLabel[First[diff]], ref["Path"], dynamicLabel[Last[diff]]}]] & /@
          Rest[group]]],
    Values[GroupBy[DeleteDuplicatesBy[entries, #Segments &], untypedSegments]]]

ambiguousFailures[entries_List] :=
  Join[ambiguousNameFailures[entries], ambiguousTypeFailures[entries]]

(* -- All checks *)

routeItemFailures[routeItems_List] :=
  With[{entries = Cases[routeItems, _Association]},
    Join[
      Cases[routeItems, invalidRoute[path_, item_] :>
        routeFailure["invalidRoute", <|"Path" -> path|>, {Short[InputForm[item], 2]}]],
      duplicateFailures[entries],
      ambiguousFailures[entries],
      Join @@ Map[Join[typeFailures[#], methodFailures[#]] &, entries]]]

(* The route entries when the table is valid. Otherwise issues each problem's
   message and Throws to $APIRouterError; APIRouter catches the Throw and serves the
   fallback router. *)
validateRouteItems[routeItems_List] :=
  With[{failures = routeItemFailures[routeItems]},
    If[failures === {}, routeItems,
      Scan[APIRouterWarn[First[#], Sequence @@ #["MessageParameters"]] &, failures];
      APIRouterError["invalidRouter", Length[failures]]]]

APIRouterValidate[routes_] := routeItemFailures[flattenRoutes[routes]]

(* -- Sort ---------------------------------------------------------------------- *)

(* Matching order of the generated rules: most specific first, independent of the
   order routes were listed in. Paths are compared segment by segment; at the first
   difference a literal segment sorts before a dynamic one, and a path sorts after
   any longer path it is a prefix of. So /users/me precedes /users/{id}, and
   /users/{id}/posts precedes /users/{id}. Ties keep their listed order.

   Each entry gets a rank vector (literal 0, dynamic 1, end of path 2) padded with 2
   to a common length, so canonical order of the vectors is lexicographic. *)
segmentRank[{"literal", __}] := 0
segmentRank[{"dynamic", __}] := 1

sortEntries[{}] := {}
sortEntries[entries_List] :=
  With[{width = 1 + Max[Length[#["Segments"]] & /@ entries]},
    entries[[
      Ordering[
        MapIndexed[
          Append[PadRight[segmentRank /@ #1["Segments"], width, 2], First[#2]] &,
          entries]]]]]

(* -- Rule generation ----------------------------------------------------------- *)

(* Pattern variable bound to the dynamic segment called name. *)
paramVariable[name_String] := Symbol["MaximilienTirard`APIRouter`Private`pathParam$" <> name]

segmentPattern[{"literal", lit_String}] := "/" <> lit
segmentPattern[{"dynamic", name_String, type_String}] :=
  "/" ~~ Pattern[Evaluate[paramVariable[name]], typePattern[type]]

(* Anchored at both ends: URLDispatcher matches by prefix otherwise. *)
pathPattern[{}] := StartOfString ~~ "/" ~~ EndOfString
pathPattern[segments_List] :=
  StringExpression[StartOfString, Sequence @@ segmentPattern /@ segments, EndOfString]

(* {"id" -> coerceParam["Integer", pathParam$id], ...}, inert until the rule fires and
   the pattern variables are replaced by the matched strings. A List, not an
   Association: rule substitution does not reach inside an already-built (atomic)
   Association, so the Association is built in the rule's right side. *)
pathParamRules[segments_List] :=
  Cases[segments,
    {"dynamic", name_, type_} :> (name -> coerceParam[type, paramVariable[name]])]

entryRule[entry_Association] :=
  With[{lhs      = pathPattern[entry["Segments"]],
        handlers = entry["Handlers"],
        params   = pathParamRules[entry["Segments"]]},
    lhs :> MethodDispatch[handlers, Association[params]]]

(* -- APIRouter ----------------------------------------------------------------- *)

(* An invalid table never yields a partial route set: validateRouteItems Throws to
   $APIRouterError, and any Throw during construction is caught here and replaced by
   a router that answers every request with a JSON 500. The inner Catch takes tagged
   Throws; the outer Catch takes untagged ones, told apart from a normal result by
   the "Built" marker. A Throw not from validateRouteItems has issued no message yet,
   so it is reported with APIRouter::uncaughtThrow. *)
APIRouter[routes_] :=
  Replace[
    Catch[{"Built",
      Catch[
        URLDispatcher[
          entryRule /@ sortEntries[validateRouteItems[flattenRoutes[routes]]]],
        _,
        fallbackRouter]}],
    {{"Built", router_} :> router,
     thrown_ :> fallbackRouter[thrown, "(untagged)"]}]

fallbackRouter[_, $APIRouterError] := $fallbackRouter
fallbackRouter[value_, tag_] := (
  APIRouterWarn["uncaughtThrow", Short[InputForm[value], 2], Short[InputForm[tag], 2]];
  $fallbackRouter)

$fallbackRouter = URLDispatcher[{StartOfString ~~ ___ :> internalErrorResponse[]}];

End[]
