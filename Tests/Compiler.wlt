(* Compiler.wlt \[LongDash] Unit tests for MaximilienTirard`APIRouter`Private`Compiler *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];

(* -- ParsePathString ----------------------------------------------------------- *)

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParsePathString["/users"],
  {{"literal", "users"}},
  TestID -> "ParsePathString-literal-only"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParsePathString["/users/{id}"],
  {{"literal", "users"}, {"dynamic", "id", "String"}},
  TestID -> "ParsePathString-one-param"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParsePathString["/users/{id:Integer}"],
  {{"literal", "users"}, {"dynamic", "id", "Integer"}},
  TestID -> "ParsePathString-typed-param"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`ParsePathString["/users/{id:Integer}/posts/{postId}"],
  {{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"}, {"dynamic","postId","String"}},
  TestID -> "ParsePathString-nested"
]

(* Unknown type should throw *)
VerificationTest[
  Quiet[
    Catch[
      MaximilienTirard`APIRouter`Private`ParsePathString["/users/{id:Banana}"],
      MaximilienTirard`APIRouter`Private`$APIRouterError
    ],
    {APIRouter::invalidType}
  ],
  $Failed,
  TestID -> "ParsePathString-unknown-type"
]

(* -- PathToLHS ----------------------------------------------------------------- *)

VerificationTest[
  MaximilienTirard`APIRouter`Private`PathToLHS[{{"literal", "users"}}],
  "StartOfString ~~ \"/users\" ~~ EndOfString",
  TestID -> "PathToLHS-literal-only"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`PathToLHS[{{"literal","users"}, {"dynamic","id","Integer"}}],
  "StartOfString ~~ \"/users/\" ~~ herald$id:DigitCharacter.. ~~ EndOfString",
  TestID -> "PathToLHS-one-param"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`PathToLHS[
    {{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"}, {"dynamic","postId","String"}}
  ],
  "StartOfString ~~ \"/users/\" ~~ herald$id:DigitCharacter.. ~~ \"/posts/\" ~~ herald$postId:Except[\"/\"].. ~~ EndOfString",
  TestID -> "PathToLHS-nested"
]

(* -- PathToParams -------------------------------------------------------------- *)

VerificationTest[
  MaximilienTirard`APIRouter`Private`PathToParams[{{"literal", "users"}}],
  "<||>",
  TestID -> "PathToParams-no-params"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`PathToParams[{{"literal","users"}, {"dynamic","id","Integer"}}],
  "<|\"id\" -> FromDigits[herald$id]|>",
  TestID -> "PathToParams-integer-coercion"
]

VerificationTest[
  MaximilienTirard`APIRouter`Private`PathToParams[{{"literal","users"}, {"dynamic","id","String"}}],
  "<|\"id\" -> herald$id|>",
  TestID -> "PathToParams-string-identity"
]
