(* index.wl \[LongDash] API entry point.
   Human-authored. Do not delete or regenerate.

   Before serving, run the build step:
     wolframscript -file ../../build.wl -- api/ _router.wl
*)

$HeraldRoot = DirectoryName[$InputFileName];

(* Load Herald runtime *)
Get[$HeraldRoot <> "../../Kernel/Herald.wl"];

(* Load generated router - produced by build.wl *)
Get[$HeraldRoot <> "_router.wl"]
