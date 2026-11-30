(* init.wl - Loader file of the MaximilienTirard/APIRouter paclet (Structured
   Package Format). Needs["MaximilienTirard`APIRouter`"] resolves to this file;
   PackageInitialize reads every other .wl file in Kernel/.

   Symbol scopes:
     PackageExported  MaximilienTirard`APIRouter`
     PackageScoped    MaximilienTirard`APIRouter`PackageScope`
     everything else  MaximilienTirard`APIRouter`<File>`Private`
*)

(* Clear all paclet symbols so that reloading the paclet in a session starts from
   a clean state. *)
With[{names = Names["MaximilienTirard`APIRouter`" ~~ __]},
  Unprotect @@ names;
  ClearAll @@ names
];

PackageInitialize["MaximilienTirard`APIRouter`"]
