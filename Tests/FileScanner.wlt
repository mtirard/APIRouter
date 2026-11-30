(* FileScanner.wlt \[LongDash] Unit tests for MaximilienTirard`APIRouter`Private`FileScanner *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];

(* -- ParseFileName ------------------------------------------------------------- *)

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParseFileName["index.wl"],
  "index",
  TestID -> "ParseFileName-index"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParseFileName["users.wl"],
  {"literal", "users"},
  TestID -> "ParseFileName-literal"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParseFileName["[id].wl"],
  {"dynamic", "id"},
  TestID -> "ParseFileName-dynamic"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParseFileName["[postId].wl"],
  {"dynamic", "postId"},
  TestID -> "ParseFileName-dynamic-camel"
]

(* -- ParseDirName -------------------------------------------------------------- *)

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParseDirName["[id]"],
  {"dynamic", "id"},
  TestID -> "ParseDirName-dynamic"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParseDirName["posts"],
  {"literal", "posts"},
  TestID -> "ParseDirName-literal"
]

(* -- LoadHandlerFile: invalid return value ------------------------------------- *)

(* A file that returns a non-Association should throw *)
Module[{tmpFile = $TemporaryDirectory <> "/herald_test_bad_handler.wl"},
  Export[tmpFile, "42", "String"];  (* file that evaluates to an Integer *)
  VerificationTest[
    Quiet[
      Catch[MaximilienTirard`APIRouter`Private`LoadHandlerFile[tmpFile], MaximilienTirard`APIRouter`Private`$APIRouterError],
      {APIRouter::invalidHandler, APIRouter::handlerLoadFailed}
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
      Catch[MaximilienTirard`APIRouter`Private`LoadHandlerFile[tmpFile], MaximilienTirard`APIRouter`Private`$APIRouterError],
      {APIRouter::unknownMethod}
    ],
    $Failed,
    TestID -> "LoadHandlerFile-unknown-method"
  ];
  DeleteFile[tmpFile]
]

(* -- LoadHandlerFile: APIOperation handlers ---------------------------------------- *)

(* A valid APIOperation handler should be accepted *)
Module[{tmpFile = $TemporaryDirectory <> "/herald_test_endpoint_valid.wl"},
  Export[tmpFile,
    "<|\"GET\" -> MaximilienTirard`APIRouter`APIOperation[<||>, Function[HTTPResponse[200, \"\"]]]|>",
    "String"];
  VerificationTest[
    AssociationQ[MaximilienTirard`APIRouter`Private`LoadHandlerFile[tmpFile]],
    True,
    TestID -> "LoadHandlerFile-endpoint-valid"
  ];
  DeleteFile[tmpFile]
]

(* An APIOperation with a non-Association spec should throw *)
Module[{tmpFile = $TemporaryDirectory <> "/herald_test_endpoint_badspec.wl"},
  Export[tmpFile,
    "<|\"GET\" -> MaximilienTirard`APIRouter`APIOperation[\"notanassoc\", Function[HTTPResponse[200, \"\"]]]|>",
    "String"];
  VerificationTest[
    Quiet[
      Catch[MaximilienTirard`APIRouter`Private`LoadHandlerFile[tmpFile], MaximilienTirard`APIRouter`Private`$APIRouterError],
      {APIRouter::invalidOperationSpec}
    ],
    $Failed,
    TestID -> "LoadHandlerFile-endpoint-invalid-spec"
  ];
  DeleteFile[tmpFile]
]

(* -- ScanDirectory: ambiguous dynamic files ------------------------------------ *)

Module[{tmpDir = $TemporaryDirectory <> "/herald_test_ambiguous/"},
  CreateDirectory[tmpDir];
  Export[tmpDir <> "[id].wl",   "<|\"GET\" -> Function[{p}, p]|>", "String"];
  Export[tmpDir <> "[slug].wl", "<|\"GET\" -> Function[{p}, p]|>", "String"];
  VerificationTest[
    Quiet[
      Catch[MaximilienTirard`APIRouter`Private`ScanDirectory[tmpDir], MaximilienTirard`APIRouter`Private`$APIRouterError],
      {APIRouter::ambiguousDynamic}
    ],
    $Failed,
    TestID -> "ScanDirectory-ambiguous-dynamic"
  ];
  DeleteDirectory[tmpDir, DeleteContents -> True]
]

(* -- ScanDirectory: happy path ------------------------------------------------- *)

Module[{tmpDir = $TemporaryDirectory <> "/herald_test_happy/"},
  CreateDirectory[tmpDir];
  CreateDirectory[tmpDir <> "[id]"];
  Export[tmpDir <> "index.wl",       "<|\"GET\" -> Function[{p}, \"list\"]|>",   "String"];
  Export[tmpDir <> "[id]/index.wl",  "<|\"GET\" -> Function[{p}, \"item\"]|>",   "String"];

  VerificationTest[
    Module[{routes = MaximilienTirard`APIRouter`Private`ScanDirectory[tmpDir]},
      {Length[routes], Map[First, routes]}
    ],
    {2, {"/", "/{id}"}},
    TestID -> "ScanDirectory-happy"
  ];
  DeleteDirectory[tmpDir, DeleteContents -> True]
]
