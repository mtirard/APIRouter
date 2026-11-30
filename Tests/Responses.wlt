(* Responses.wlt - conversion of handler return values into HTTP responses *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];
Get[FileNameJoin[{DirectoryName[$InputFileName], "HTTPTestHelpers.wl"}]];

get[handler_] :=
  APIRouterTests`sendRequest[
    APIRouter[{"/r" -> <|"GET" -> handler|>}],
    HTTPRequest["http://localhost/r", <|"Method" -> "GET"|>]]

(* -- Association and List become JSON ------------------------------------------ *)

VerificationTest[
  KeyTake[get[<|"id" -> 42, "name" -> "ada"|> &], {"StatusCode", "ContentType", "Body"}],
  <|"StatusCode" -> 200, "ContentType" -> "application/json",
    "Body" -> <|"id" -> 42, "name" -> "ada"|>|>,
  TestID -> "Responses-association-becomes-json-200"
]

VerificationTest[
  KeyTake[get[{1, "two", <|"three" -> 3|>} &], {"StatusCode", "ContentType", "Body"}],
  <|"StatusCode" -> 200, "ContentType" -> "application/json",
    "Body" -> {1, "two", <|"three" -> 3|>}|>,
  TestID -> "Responses-list-becomes-json-array"
]

(* -- "Status" spec key ------------------------------------------------------------ *)

VerificationTest[
  KeyTake[get[APIOperation[<|"Status" -> 201|>, <|"created" -> True|> &]],
    {"StatusCode", "ContentType", "Body"}],
  <|"StatusCode" -> 201, "ContentType" -> "application/json",
    "Body" -> <|"created" -> True|>|>,
  TestID -> "Responses-APIOperation-Status-sets-success-status"
]

VerificationTest[
  get[APIOperation[<||>, <|"ok" -> True|> &]]["StatusCode"],
  200,
  TestID -> "Responses-APIOperation-without-Status-defaults-to-200"
]

VerificationTest[
  KeyTake[
    APIRouterTests`sendRequest[
      APIRouter[{"/r" -> <|"GET" -> APIOperation[
        <|"Status" -> 201, "Query" -> <|"n" -> "Integer"|>|>, <|"n" -> #n|> &]|>}],
      HTTPRequest["http://localhost/r?n=abc", <|"Method" -> "GET"|>]],
    {"StatusCode", "ContentType"}],
  <|"StatusCode" -> 422, "ContentType" -> "application/json"|>,
  TestID -> "Responses-Status-does-not-override-validation-errors"
]

(* -- Null becomes 204 ------------------------------------------------------------- *)

VerificationTest[
  get[Null &],
  <|"StatusCode" -> 204, "ContentType" -> None, "Headers" -> <||>, "Body" -> ""|>,
  TestID -> "Responses-Null-becomes-204-without-body-or-content-type"
]

(* -- HTTPResponse passes through -------------------------------------------------- *)

VerificationTest[
  Module[{resp = get[HTTPResponse["short and stout",
            <|"StatusCode" -> 418, "ContentType" -> "text/plain",
              "Headers" -> {"X-Teapot" -> "yes"}|>] &]},
    {resp["StatusCode"], resp["ContentType"], resp["Headers"]["x-teapot"], resp["Body"]}
  ],
  (* HTTPResponse itself adds the charset to text content types *)
  {418, "text/plain;charset=utf-8", "yes", "short and stout"},
  TestID -> "Responses-HTTPResponse-passes-through-unchanged"
]

(* -- Unconvertible values become 500 with a warning ------------------------------- *)

VerificationTest[
  KeyTake[get["plain string" &], {"StatusCode", "ContentType"}],
  <|"StatusCode" -> 500, "ContentType" -> "application/json"|>,
  {APIRouter::badReturn},
  TestID -> "Responses-String-is-not-converted-500-with-warning"
]

VerificationTest[
  get[<|"when" -> Now|> &]["StatusCode"],
  500,
  {APIRouter::badReturn},
  TestID -> "Responses-non-JSON-value-in-Association-500-with-warning"
]

VerificationTest[
  get[HTTPResponse[404, "not a valid HTTPResponse form"] &]["StatusCode"],
  500,
  {APIRouter::badReturn},
  TestID -> "Responses-invalid-HTTPResponse-500-with-warning"
]
