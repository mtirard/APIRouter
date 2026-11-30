(* FileScanner.wl - Scans a file tree and produces the APIRouter IR.

   Output: a flat list of Route[pathString, handlersAssociation] expressions.

   pathString examples:
     "/users"
     "/users/{id}"
     "/users/{id:Integer}/posts/{postId}"

   handlersAssociation:
     <|"GET" -> Function[{params}, ...], "DELETE" -> Function[{params}, ...]|>
*)

Begin["MaximilienTirard`APIRouter`Private`"]

$ValidMethods = {"GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"};
$ValidTypes   = {"String", "Integer", "Number", "Boolean", "UUID"};

(* -- Filename parsing ---------------------------------------------------------- *)

(* ParseFileName["index.wl"]        -> "index"
   ParseFileName["users.wl"]        -> {"literal", "users"}
   ParseFileName["[id].wl"]         -> {"dynamic", "id"}
   ParseFileName["[postId].wl"]     -> {"dynamic", "postId"}

   ParseDirName["[id]"]             -> {"dynamic", "id"}
   ParseDirName["posts"]            -> {"literal", "posts"}
*)

ParseFileName[fileName_String] :=
  Module[{base = StringDrop[fileName, -3]},  (* strip ".wl" *)
    Which[
      base === "index",
        "index",
      StringMatchQ[base, "[" ~~ LetterCharacter ~~ (LetterCharacter | DigitCharacter)... ~~ "]"],
        {"dynamic", StringTake[base, {2, -2}]},  (* strip [ ] *)
      True,
        {"literal", base}
    ]
  ]

ParseDirName[dirName_String] :=
  Which[
    StringMatchQ[dirName, "[" ~~ LetterCharacter ~~ (LetterCharacter | DigitCharacter)... ~~ "]"],
      {"dynamic", StringTake[dirName, {2, -2}]},
    True,
      {"literal", dirName}
  ]

(* -- Handler file loading ------------------------------------------------------ *)

(* Load a handler .wl file and validate its return value.
   Returns the handlers Association, or throws APIRouterError. *)
LoadHandlerFile[file_String] :=
  Module[{handlers, result},
    result = Quiet[Check[Get[file], $Failed, {Get::noopen, Get::ioerr}]];

    If[result === $Failed || FailureQ[result],
      APIRouterError["handlerLoadFailed", file, result]
    ];

    If[!AssociationQ[result],
      APIRouterError["invalidHandler", file, result]
    ];

    If[Length[result] === 0,
      APIRouterWarn["emptyHandlers", file]
    ];

    (* Validate each method key and handler value *)
    KeyValueMap[
      Function[{method, handler},
        If[!MemberQ[$ValidMethods, method],
          APIRouterError["unknownMethod", file, method]
        ];
        If[!MatchQ[handler, _Function | _Symbol | _CompiledFunction | MaximilienTirard`APIRouter`APIOperation[_, _]],
          APIRouterError["invalidHandlerValue", file, method, handler]
        ];
        (* Validate APIOperation spec structure *)
        If[MatchQ[handler, MaximilienTirard`APIRouter`APIOperation[_, _]],
          Module[{spec = handler[[1]]},
            If[!AssociationQ[spec],
              APIRouterError["invalidOperationSpec", file, method, spec]
            ];
            If[KeyExistsQ[spec, "Query"],
              If[!AssociationQ[spec["Query"]],
                APIRouterError["invalidQuerySpec", file, method, spec["Query"]]
              ];
              (* Warn on reserved param name "Body" *)
              If[KeyExistsQ[spec["Query"], "Body"],
                APIRouterWarn["reservedParamName", file, "Body", method]
              ]
            ]
          ]
        ]
      ],
      result
    ];

    (* Warnings *)
    If[KeyExistsQ[result, "HEAD"] && !KeyExistsQ[result, "GET"],
      APIRouterWarn["headWithoutGet", file]
    ];

    result
  ]

(* -- Directory scanning -------------------------------------------------------- *)

(* Top-level entry point *)
ScanDirectory[rootDir_String] :=
  If[!DirectoryQ[rootDir],
    APIRouterError["sourceNotFound", rootDir],
    ScanDirectory[rootDir, rootDir, ""]
  ]

(* Internal recursive scan.
   rootDir:    the root of the API tree (for error messages)
   currentDir: the directory currently being scanned
   pathPrefix: the URL path accumulated so far (e.g. "/users/{id}")
   Returns a flat list of Route[path, handlers] expressions. *)
ScanDirectory[rootDir_String, currentDir_String, pathPrefix_String] :=
  Module[
    {entries, wlFiles, subdirs,
     dynamicFiles, indexFile, literalFiles,
     dynamicDirs, literalDirs,
     routes = {}},

    entries = FileNames["*", currentDir];
    wlFiles = Select[entries, FileExistsQ[#] && StringEndsQ[#, ".wl"] &];
    subdirs = Select[entries, DirectoryQ];

    (* Exclude build artifacts *)
    wlFiles = Select[wlFiles, FileNameTake[#] =!= "_router.wl" &];

    (* Partition .wl files *)
    indexFile    = SelectFirst[wlFiles, FileNameTake[#] === "index.wl" &, None];
    dynamicFiles = Select[wlFiles,
      StringMatchQ[FileNameTake[#], "[" ~~ __ ~~ "].wl"] &];
    literalFiles = Select[wlFiles,
      !StringMatchQ[FileNameTake[#], "[" ~~ __ ~~ "].wl"] &&
      FileNameTake[#] =!= "index.wl" &];

    (* Error: multiple dynamic files at this level *)
    If[Length[dynamicFiles] > 1,
      APIRouterError["ambiguousDynamic",
        FileNameTake[dynamicFiles[[1]]],
        FileNameTake[dynamicFiles[[2]]],
        currentDir]
    ];

    (* index.wl -> route for the directory path itself *)
    If[indexFile =!= None,
      AppendTo[routes,
        Route[
          If[pathPrefix === "", "/", pathPrefix],
          LoadHandlerFile[indexFile]
        ]
      ]
    ];

    (* [param].wl -> dynamic route *)
    If[Length[dynamicFiles] === 1,
      Module[{parsed = ParseFileName[FileNameTake[dynamicFiles[[1]]]], seg},
        seg = "{" <> parsed[[2]] <> "}";
        AppendTo[routes,
          Route[pathPrefix <> "/" <> seg, LoadHandlerFile[dynamicFiles[[1]]]]
        ]
      ]
    ];

    (* literal.wl -> static route *)
    routes = Join[routes, Map[
      Function[f,
        Module[{parsed = ParseFileName[FileNameTake[f]]},
          Route[pathPrefix <> "/" <> parsed[[2]], LoadHandlerFile[f]]
        ]
      ],
      literalFiles
    ]];

    (* Partition subdirectories *)
    dynamicDirs = Select[subdirs,
      StringMatchQ[FileNameTake[#], "[" ~~ __ ~~ "]"] &];
    literalDirs = Select[subdirs,
      !StringMatchQ[FileNameTake[#], "[" ~~ __ ~~ "]"] &];

    (* Error: multiple dynamic directories at this level *)
    If[Length[dynamicDirs] > 1,
      APIRouterError["ambiguousDynamic",
        FileNameTake[dynamicDirs[[1]]],
        FileNameTake[dynamicDirs[[2]]],
        currentDir]
    ];

    (* Recurse into dynamic directories.
       Map returns a list-of-lists; Catenate flattens one level. *)
    routes = Join[routes, Catenate[Map[
      Function[dir,
        Module[{parsed = ParseDirName[FileNameTake[dir]], seg},
          seg = "{" <> parsed[[2]] <> "}";
          ScanDirectory[rootDir, dir, pathPrefix <> "/" <> seg]
        ]
      ],
      dynamicDirs
    ]]];

    (* Recurse into literal directories *)
    routes = Join[routes, Catenate[Map[
      Function[dir,
        ScanDirectory[rootDir, dir, pathPrefix <> "/" <> FileNameTake[dir]]
      ],
      literalDirs
    ]]];

    routes
  ]

End[]
