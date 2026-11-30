#!/usr/bin/env wolframscript
(* RunTests.wl \[LongDash] Herald test runner. *)

$HeraldRoot = DirectoryName[$InputFileName] <> "../";

Get[$HeraldRoot <> "Kernel/Herald.wl"];
Get[$HeraldRoot <> "Kernel/Errors.wl"];
Get[$HeraldRoot <> "Kernel/FileScanner.wl"];
Get[$HeraldRoot <> "Kernel/Compiler.wl"];

Needs["MUnit`"]  (* Wolfram's unit testing framework *)

results = TestReport[{
  $HeraldRoot <> "Tests/FileScanner.wlt",
  $HeraldRoot <> "Tests/Compiler.wlt",
  $HeraldRoot <> "Tests/Runtime.wlt"
}];

Print["Tests passed: ", results["TestsSucceededCount"]];
Print["Tests failed: ", results["TestsFailedCount"]];

If[results["TestsFailedCount"] > 0, Exit[1], Exit[0]]
