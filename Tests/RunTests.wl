#!/usr/bin/env wolframscript
(* RunTests.wl \[LongDash] Herald test runner. *)

$HeraldRoot = DirectoryName[$InputFileName] <> "../";

Get[$HeraldRoot <> "Sources/Errors.wl"];
Get[$HeraldRoot <> "Sources/FileScanner.wl"];
Get[$HeraldRoot <> "Sources/Compiler.wl"];

Needs["MUnit`"]  (* Wolfram's unit testing framework *)

results = TestReport[{
  $HeraldRoot <> "Tests/FileScanner.wlt",
  $HeraldRoot <> "Tests/Compiler.wlt"
}];

Print["Tests passed: ", results["TestsSucceededCount"]];
Print["Tests failed: ", results["TestsFailedCount"]];

If[results["TestsFailedCount"] > 0, Exit[1], Exit[0]]
