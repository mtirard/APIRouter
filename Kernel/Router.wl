(* Router.wl - Builds the URLDispatcher returned by APIRouter[routes].

   Pipeline, one function per step:
     flattenRoutes   route table           -> list of route entries (the IR)
     validateEntries entries               -> entries (rejects invalid tables)
     sortEntries     entries               -> entries in matching order
     entryRule       entry                 -> RuleDelayed[pattern, dispatch]

   IR: a flat list of route entries, one per leaf route. An entry is an Association
     <|"Path"     -> "/users/{id:Integer}",
       "Segments" -> {{"literal", "users"}, {"dynamic", "id", "Integer"}},
       "Handlers" -> <|"GET" -> ..., "DELETE" -> ...|>|>

   The dispatcher is built as an expression: the evaluated handler Association is
   injected into the held right side of each rule with With. No code strings.
*)

Begin["MaximilienTirard`APIRouter`Private`"]

$ValidTypes = {"String", "Integer", "Number", "Boolean", "UUID"};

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

flattenRoutes[prefix_String, routes_List] :=
  Catenate[flattenRoute[prefix, #] & /@ routes]

flattenRoute[prefix_String, (Rule | RuleDelayed)[path_String, children_List]] :=
  flattenRoutes[prefix <> path, children]
flattenRoute[prefix_String, (Rule | RuleDelayed)[path_String, handlers_]] :=
  {routeEntry[prefix <> path, handlers]}

(* -- Validate ------------------------------------------------------------------ *)

(* Route-table checks run here, before any rule is generated. *)
validateEntries[entries_List] := entries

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

(* String pattern matching one dynamic segment value, by declared type. *)
hexRun[n_Integer] := Repeated[HexadecimalCharacter, {n}]

typePattern["String"]  := Except["/"]..
typePattern["Integer"] := DigitCharacter..
typePattern["Number"]  := ("-" | "") ~~ DigitCharacter.. ~~ ("" | ("." ~~ DigitCharacter..))
typePattern["Boolean"] := "true" | "false"
typePattern["UUID"]    :=
  hexRun[8] ~~ "-" ~~ hexRun[4] ~~ "-" ~~ hexRun[4] ~~ "-" ~~ hexRun[4] ~~ "-" ~~ hexRun[12]

(* Coerce a matched segment string to its declared type. Only evaluates on strings,
   so it stays inert inside the generated rule until the pattern has matched. *)
coerceParam["String",  s_String] := s
coerceParam["Integer", s_String] := FromDigits[s]
coerceParam["Number",  s_String] := ToExpression[s]
coerceParam["Boolean", s_String] := s === "true"
coerceParam["UUID",    s_String] := s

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

APIRouter[routes_List] :=
  URLDispatcher[
    entryRule /@ sortEntries[validateEntries[flattenRoutes[routes]]]]

End[]
