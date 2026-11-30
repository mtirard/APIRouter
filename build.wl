#!/usr/bin/env wolframscript
(* build.wl \[LongDash] APIRouter build step entry point.

   Usage:
     wolframscript -file build.wl -- <source-dir> <output-file>

   Example:
     wolframscript -file build.wl -- examples/simple-api/api/ examples/simple-api/_router.wl
*)

PacletDirectoryLoad[DirectoryName[$InputFileName]];
Needs["MaximilienTirard`APIRouter`"];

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
    MaximilienTirard`APIRouter`Private`ScanDirectory[sourceDir],
    MaximilienTirard`APIRouter`Private`$APIRouterError,
    Function[{val, tag}, (Print["APIRouter: build failed."]; Exit[1])]
  ];

  If[FailureQ[routes] || routes === $Failed,
    Print["APIRouter: build failed."];
    Exit[1]
  ];

  If[Length[routes] === 0,
    Print["APIRouter: warning: no handler files found in ", sourceDir];
  ];

  (* Compile IR -> URLDispatcher code string *)
  code = Catch[
    MaximilienTirard`APIRouter`Private`CompileRoutes[routes, sourceDir],
    MaximilienTirard`APIRouter`Private`$APIRouterError,
    Function[{val, tag}, (Print["APIRouter: build failed."]; Exit[1])]
  ];

  (* Write output *)
  Export[outputFile, code, "String"];

  Print["APIRouter: wrote ", outputFile, " (", Length[routes], " route(s))"];
]
