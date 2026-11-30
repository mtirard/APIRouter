(* index.wl \[LongDash] API entry point.
   Human-authored. Do not delete or regenerate.

   Before serving, run the build step:
     wolframscript -file ../../build.wl -- api/ _router.wl
*)

PacletDirectoryLoad[FileNameJoin[{DirectoryName[$InputFileName], "..", ".."}]];

(* Load the APIRouter runtime *)
Needs["MaximilienTirard`APIRouter`"];

(* Load generated router - produced by build.wl *)
Get[FileNameJoin[{DirectoryName[$InputFileName], "_router.wl"}]]
