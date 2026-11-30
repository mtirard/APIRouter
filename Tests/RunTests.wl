#!/usr/bin/env wolframscript
(* RunTests.wl \[LongDash] APIRouter test runner. *)

$APIRouterRoot = FileNameDrop[DirectoryName[$InputFileName], -1];

PacletDirectoryLoad[$APIRouterRoot];
Needs["MaximilienTirard`APIRouter`"];

Needs["MUnit`"]  (* Wolfram's unit testing framework *)

results = TestReport[
  FileNameJoin[{$APIRouterRoot, "Tests", #}] & /@ {
    "Paclet.wlt",
    "Router.wlt",
    "Routing.wlt",
    "Responses.wlt",
    "Runtime.wlt",
    "Validation.wlt",
    "OpenAPI.wlt",
    "OpenAPISchemas.wlt"
  }
];

Print["Tests passed: ", results["TestsSucceededCount"]];
Print["Tests failed: ", results["TestsFailedCount"]];

If[results["TestsFailedCount"] > 0, Exit[1], Exit[0]]
