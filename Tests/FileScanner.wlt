(* FileScanner.wlt \[LongDash] Unit tests for Herald`Private`FileScanner *)

$HeraldRoot = DirectoryName[$InputFileName] <> "../";
Get[$HeraldRoot <> "Sources/Errors.wl"];
Get[$HeraldRoot <> "Sources/FileScanner.wl"];

(* ── ParseFileName ───────────────────────────────────────────────────────────── *)

VerificationTest[
  Herald`Private`ParseFileName["index.wl"],
  "index",
  TestID -> "ParseFileName-index"
]

VerificationTest[
  Herald`Private`ParseFileName["users.wl"],
  {"literal", "users"},
  TestID -> "ParseFileName-literal"
]

VerificationTest[
  Herald`Private`ParseFileName["[id].wl"],
  {"dynamic", "id"},
  TestID -> "ParseFileName-dynamic"
]

VerificationTest[
  Herald`Private`ParseFileName["[postId].wl"],
  {"dynamic", "postId"},
  TestID -> "ParseFileName-dynamic-camel"
]

(* ── ParseDirName ────────────────────────────────────────────────────────────── *)

VerificationTest[
  Herald`Private`ParseDirName["[id]"],
  {"dynamic", "id"},
  TestID -> "ParseDirName-dynamic"
]

VerificationTest[
  Herald`Private`ParseDirName["posts"],
  {"literal", "posts"},
  TestID -> "ParseDirName-literal"
]

(* ── LoadHandlerFile: invalid return value ───────────────────────────────────── *)

(* A file that returns a non-Association should throw *)
Module[{tmpFile = $TemporaryDirectory <> "/herald_test_bad_handler.wl"},
  Export[tmpFile, "42", "String"];  (* file that evaluates to an Integer *)
  VerificationTest[
    Quiet[
      Catch[Herald`Private`LoadHandlerFile[tmpFile], Herald`Private`$HeraldError],
      {Herald::invalidHandler, Herald::handlerLoadFailed}
    ],
    $Failed,
    TestID -> "LoadHandlerFile-non-association"
  ];
  DeleteFile[tmpFile]
]

(* A file that returns an Association with an unknown method should throw *)
Module[{tmpFile = $TemporaryDirectory <> "/herald_test_bad_method.wl"},
  Export[tmpFile, "<|\"FETCH\" -> Function[{p}, p]|>", "String"];
  VerificationTest[
    Quiet[
      Catch[Herald`Private`LoadHandlerFile[tmpFile], Herald`Private`$HeraldError],
      {Herald::unknownMethod}
    ],
    $Failed,
    TestID -> "LoadHandlerFile-unknown-method"
  ];
  DeleteFile[tmpFile]
]

(* ── ScanDirectory: ambiguous dynamic files ──────────────────────────────────── *)

Module[{tmpDir = $TemporaryDirectory <> "/herald_test_ambiguous/"},
  CreateDirectory[tmpDir];
  Export[tmpDir <> "[id].wl",   "<|\"GET\" -> Function[{p}, p]|>", "String"];
  Export[tmpDir <> "[slug].wl", "<|\"GET\" -> Function[{p}, p]|>", "String"];
  VerificationTest[
    Quiet[
      Catch[Herald`Private`ScanDirectory[tmpDir], Herald`Private`$HeraldError],
      {Herald::ambiguousDynamic}
    ],
    $Failed,
    TestID -> "ScanDirectory-ambiguous-dynamic"
  ];
  DeleteDirectory[tmpDir, DeleteContents -> True]
]

(* ── ScanDirectory: happy path ───────────────────────────────────────────────── *)

Module[{tmpDir = $TemporaryDirectory <> "/herald_test_happy/"},
  CreateDirectory[tmpDir];
  CreateDirectory[tmpDir <> "[id]"];
  Export[tmpDir <> "index.wl",       "<|\"GET\" -> Function[{p}, \"list\"]|>",   "String"];
  Export[tmpDir <> "[id]/index.wl",  "<|\"GET\" -> Function[{p}, \"item\"]|>",   "String"];

  VerificationTest[
    Module[{routes = Herald`Private`ScanDirectory[tmpDir]},
      {Length[routes], Map[First, routes]}
    ],
    {2, {"/", "/{id}"}},
    TestID -> "ScanDirectory-happy"
  ];
  DeleteDirectory[tmpDir, DeleteContents -> True]
]
