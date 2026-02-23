#!/usr/bin/env wolframscript
(* build.wl \[LongDash] Herald build step entry point.

   Usage:
     wolframscript -file build.wl -- <source-dir> <output-file>

   Example:
     wolframscript -file build.wl -- examples/simple-api/api/ examples/simple-api/_router.wl
*)

$HeraldRoot = DirectoryName[$InputFileName];

Get[$HeraldRoot <> "Kernel/Herald.wl"];
Get[$HeraldRoot <> "Kernel/Errors.wl"];
Get[$HeraldRoot <> "Kernel/FileScanner.wl"];
Get[$HeraldRoot <> "Kernel/Compiler.wl"];

Module[{args, sourceDir, outputFile, routes, code},

  (* $ScriptCommandLine is the full wolframscript invocation including flags.
     Find the "--" separator and take the user args after it. *)
  args = Rest[$ScriptCommandLine /. {___, "--", rest___} :> {"--", rest}];

  If[Length[args] < 2,
    Print["Usage: wolframscript -file build.wl -- <source-dir> <output-file>"];
    Exit[1]
  ];

  sourceDir  = args[[1]];
  outputFile = args[[2]];

  (* Scan file tree -> IR *)
  routes = Catch[
    Herald`Private`ScanDirectory[sourceDir],
    Herald`Private`$HeraldError,
    Function[{val, tag}, (Print["Herald: build failed."]; Exit[1])]
  ];

  If[FailureQ[routes] || routes === $Failed,
    Print["Herald: build failed."];
    Exit[1]
  ];

  If[Length[routes] === 0,
    Print["Herald: warning: no handler files found in ", sourceDir];
  ];

  (* Compile IR -> URLDispatcher code string *)
  code = Catch[
    Herald`Private`CompileRoutes[routes, sourceDir],
    Herald`Private`$HeraldError,
    Function[{val, tag}, (Print["Herald: build failed."]; Exit[1])]
  ];

  (* Write output *)
  Export[outputFile, code, "String"];

  Print["Herald: wrote ", outputFile, " (", Length[routes], " route(s))"];
]
