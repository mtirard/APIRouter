#!/usr/bin/env wolframscript
(* RunTests.wl \[LongDash] APIRouter test runner. *)

$APIRouterRoot = FileNameDrop[DirectoryName[$InputFileName], -1];

PacletDirectoryLoad[$APIRouterRoot];
Needs["MaximilienTirard`APIRouter`"];

Needs["MUnit`"]  (* Wolfram's unit testing framework *)

results = TestReport[
  FileNameJoin[Prepend[#, $APIRouterRoot]] & /@ {
    {"Tests", "Paclet.wlt"},
    {"Tests", "Router.wlt"},
    {"Tests", "Routing.wlt"},
    {"Tests", "Responses.wlt"},
    {"Tests", "Runtime.wlt"},
    {"Tests", "Validation.wlt"},
    {"Tests", "OpenAPI.wlt"},
    {"Tests", "OpenAPISchemas.wlt"},
    {"examples", "simple-api", "SimpleAPI", "Tests", "SimpleAPI.wlt"}
  }
];

Print["Tests passed: ", results["TestsSucceededCount"]];
Print["Tests failed: ", results["TestsFailedCount"]];

If[results["TestsFailedCount"] > 0, Exit[1], Exit[0]]
