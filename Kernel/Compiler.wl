(* Compiler.wl - Compiles the APIRouter IR into a URLDispatcher WL code string.

   Input:  flat list of Route[pathString, handlersAssociation]
   Output: a string of valid WL code, written to _router.wl

   The output is self-contained: handler Associations are inlined via
   ToString[..., InputForm]. The only runtime dependency is MaximilienTirard`APIRouter`Private`MethodDispatch.

   Path string format:
     "/users"                           (no params)
     "/users/{id}"                      (string param, default)
     "/users/{id:Integer}/posts/{slug}" (typed params)
*)

Begin["MaximilienTirard`APIRouter`Private`"]

$ValidTypes = {"String", "Integer", "Number", "Boolean", "UUID"};

(* -- Path string parsing ------------------------------------------------------- *)

(* Parse a path string into a list of segment descriptors.
   Each segment is one of:
     {"literal", "users"}
     {"dynamic", "id", "String"}
     {"dynamic", "id", "Integer"}

   ParsePathString["/users/{id:Integer}/posts/{slug}"]
   -> {{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"}, {"dynamic","slug","String"}}
*)
ParsePathString[path_String] :=
  Module[{segments},
    segments = StringCases[path, Except["/"]..];
    Map[
      Function[seg,
        Which[
          (* {param:Type} *)
          StringMatchQ[seg,
            "{" ~~ LetterCharacter ~~ (LetterCharacter | DigitCharacter)... ~~ ":" ~~ LetterCharacter.. ~~ "}"],
            Module[{m = First@StringCases[seg,
                "{" ~~ pname:(LetterCharacter ~~ (LetterCharacter | DigitCharacter)...) ~~ ":" ~~ ptype:LetterCharacter.. ~~ "}" :> {pname, ptype}]},
              If[!MemberQ[$ValidTypes, m[[2]]],
                APIRouterError["invalidType", m[[2]], seg]
              ];
              {"dynamic", m[[1]], m[[2]]}
            ],
          (* {param} - no type, defaults to String *)
          StringMatchQ[seg,
            "{" ~~ LetterCharacter ~~ (LetterCharacter | DigitCharacter)... ~~ "}"],
            {"dynamic",
              StringTake[seg, {2, -2}],  (* strip { } *)
              "String"},
          (* literal *)
          True,
            {"literal", seg}
        ]
      ],
      segments
    ]
  ]

(* -- Pattern generation -------------------------------------------------------- *)

(* The WL StringExpression pattern for one dynamic segment.
   This is a named pattern: "id:DigitCharacter.." etc.
   These strings are embedded in the LHS of a URLDispatcher rule. *)
SegmentPattern[{"dynamic", name_String, "String"}]  := "herald$" <> name <> ":Except[\"/\"].."
SegmentPattern[{"dynamic", name_String, "Integer"}] := "herald$" <> name <> ":DigitCharacter.."
SegmentPattern[{"dynamic", name_String, "Number"}]  := "herald$" <> name <> ":(DigitCharacter|\".\"|\"-\").."
SegmentPattern[{"dynamic", name_String, "Boolean"}] := "herald$" <> name <> ":(\"true\"|\"false\")"
SegmentPattern[{"dynamic", name_String, "UUID"}]    := "herald$" <> name <> ":(HexadecimalCharacter|\"-\").."

(* Build the full LHS pattern string for a route.
   Consecutive literals are folded into one quoted string.
   Dynamic segments become named WL patterns.

   PathToLHS[{{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"}}]
   -> "StartOfString ~~ \"/users/\" ~~ id:DigitCharacter.. ~~ \"/posts\" ~~ EndOfString"
*)
PathToLHS[segments_List] :=
  Module[{parts = {}, litBuf = ""},
    Do[
      Switch[seg[[1]],
        "literal",
          litBuf = litBuf <> "/" <> seg[[2]],
        "dynamic",
          (* flush accumulated literal buffer before the dynamic segment *)
          If[litBuf =!= "", AppendTo[parts, "\"" <> litBuf <> "/\""]];
          litBuf = "";
          AppendTo[parts, SegmentPattern[seg]]
      ],
      {seg, segments}
    ];
    (* flush any remaining literal buffer *)
    If[litBuf =!= "", AppendTo[parts, "\"" <> litBuf <> "\""]];
    "StartOfString ~~ " <> StringRiffle[parts, " ~~ "] <> " ~~ EndOfString"
  ]

(* -- Param coercion ------------------------------------------------------------ *)

(* The RHS expression that coerces a matched pattern variable to its WL type.
   For the params Association in the generated rule. *)
ParamRHS[name_String, "String"]  := "herald$" <> name
ParamRHS[name_String, "Integer"] := "FromDigits[herald$" <> name <> "]"
ParamRHS[name_String, "Number"]  := "ToExpression[herald$" <> name <> "]"
ParamRHS[name_String, "Boolean"] := "(\"true\" === herald$" <> name <> ")"
ParamRHS[name_String, "UUID"]    := "herald$" <> name

(* Build the pathParams Association string for the RHS of a rule.
   PathToParams[{{"literal","users"}, {"dynamic","id","Integer"}}]
   -> "<|\"id\" -> FromDigits[id]|>" *)
PathToParams[segments_List] :=
  Module[{dynSegs = Select[segments, #[[1]] === "dynamic" &]},
    If[dynSegs === {},
      "<||>",
      "<|" <>
        StringRiffle[
          Map[Function[s, "\"" <> s[[2]] <> "\" -> " <> ParamRHS[s[[2]], s[[3]]]], dynSegs],
          ", "
        ] <>
      "|>"
    ]
  ]

(* -- Route compilation --------------------------------------------------------- *)

(* Compile one Route into a URLDispatcher rule string. *)
CompileRoute[Route[path_String, handlers_Association]] :=
  Module[{segments, lhs, params, handlersCode},
    segments     = ParsePathString[path];
    lhs          = PathToLHS[segments];
    params       = PathToParams[segments];
    handlersCode = ToString[handlers, InputForm];
    (* NOTE: ToString[..., InputForm] serialises the handlers Association.
       Handler Functions must be self-contained (no closures over external state)
       for serialisation to be correct. This is a documented constraint. *)
    lhs <> " :>\n    MaximilienTirard`APIRouter`Private`MethodDispatch[\n      " <>
      handlersCode <> ",\n      " <> params <> "\n    ]"
  ]

(* -- Full URLDispatcher generation -------------------------------------------- *)

(* Compile the full IR list into the _router.wl file content string. *)
CompileRoutes[routes_List, sourceDir_String] :=
  Module[{rules},
    rules = Map[CompileRoute, routes];
    StringJoin[
      "(* _router.wl \[LongDash] GENERATED BY HERALD, DO NOT EDIT *)\n",
      "(* Source: ", sourceDir, " *)\n",
      "(* Built:  ", DateString[], " *)\n\n",
      "URLDispatcher[{\n\n",
      StringRiffle[Map["  " <> # &, rules], ",\n\n"],
      "\n\n}]\n"
    ]
  ]

End[]
