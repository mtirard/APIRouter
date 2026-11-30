(* Paclet.wlt - paclet identity and public surface of MaximilienTirard`APIRouter` *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];

VerificationTest[
  Needs["MaximilienTirard`APIRouter`"];
  MemberQ[$Packages, "MaximilienTirard`APIRouter`"],
  True,
  TestID -> "Paclet-Needs-loads-APIRouter-context"
]

VerificationTest[
  PacletFind["MaximilienTirard/APIRouter"][[1]]["Name"],
  "MaximilienTirard/APIRouter",
  TestID -> "Paclet-manifest-name"
]

VerificationTest[
  MemberQ[Names["MaximilienTirard`APIRouter`*"], "APIOperation"],
  True,
  TestID -> "Paclet-exports-APIOperation"
]

VerificationTest[
  Names["MaximilienTirard`APIRouter`MethodDispatch"],
  {},
  TestID -> "Paclet-MethodDispatch-not-exported"
]
