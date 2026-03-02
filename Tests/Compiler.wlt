(* Compiler.wlt \[LongDash] Unit tests for Herald`Private`Compiler *)

$HeraldRoot = DirectoryName[$InputFileName] <> "../";
Get[$HeraldRoot <> "Kernel/Herald.wl"];
Get[$HeraldRoot <> "Kernel/Errors.wl"];
Get[$HeraldRoot <> "Kernel/Compiler.wl"];

(* -- ParsePathString ----------------------------------------------------------- *)

VerificationTest[
  Herald`Private`ParsePathString["/users"],
  {{"literal", "users"}},
  TestID -> "ParsePathString-literal-only"
]

VerificationTest[
  Herald`Private`ParsePathString["/users/{id}"],
  {{"literal", "users"}, {"dynamic", "id", "String"}},
  TestID -> "ParsePathString-one-param"
]

VerificationTest[
  Herald`Private`ParsePathString["/users/{id:Integer}"],
  {{"literal", "users"}, {"dynamic", "id", "Integer"}},
  TestID -> "ParsePathString-typed-param"
]

VerificationTest[
  Herald`Private`ParsePathString["/users/{id:Integer}/posts/{postId}"],
  {{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"}, {"dynamic","postId","String"}},
  TestID -> "ParsePathString-nested"
]

(* Unknown type should throw *)
VerificationTest[
  Quiet[
    Catch[
      Herald`Private`ParsePathString["/users/{id:Banana}"],
      Herald`Private`$HeraldError
    ],
    {Herald::invalidType}
  ],
  $Failed,
  TestID -> "ParsePathString-unknown-type"
]

(* -- PathToLHS ----------------------------------------------------------------- *)

VerificationTest[
  Herald`Private`PathToLHS[{{"literal", "users"}}],
  "StartOfString ~~ \"/users\" ~~ EndOfString",
  TestID -> "PathToLHS-literal-only"
]

VerificationTest[
  Herald`Private`PathToLHS[{{"literal","users"}, {"dynamic","id","Integer"}}],
  "StartOfString ~~ \"/users/\" ~~ herald$id:DigitCharacter.. ~~ EndOfString",
  TestID -> "PathToLHS-one-param"
]

VerificationTest[
  Herald`Private`PathToLHS[
    {{"literal","users"}, {"dynamic","id","Integer"}, {"literal","posts"}, {"dynamic","postId","String"}}
  ],
  "StartOfString ~~ \"/users/\" ~~ herald$id:DigitCharacter.. ~~ \"/posts/\" ~~ herald$postId:Except[\"/\"].. ~~ EndOfString",
  TestID -> "PathToLHS-nested"
]

(* -- PathToParams -------------------------------------------------------------- *)

VerificationTest[
  Herald`Private`PathToParams[{{"literal", "users"}}],
  "<||>",
  TestID -> "PathToParams-no-params"
]

VerificationTest[
  Herald`Private`PathToParams[{{"literal","users"}, {"dynamic","id","Integer"}}],
  "<|\"id\" -> FromDigits[herald$id]|>",
  TestID -> "PathToParams-integer-coercion"
]

VerificationTest[
  Herald`Private`PathToParams[{{"literal","users"}, {"dynamic","id","String"}}],
  "<|\"id\" -> herald$id|>",
  TestID -> "PathToParams-string-identity"
]
