(* Routing.wlt - route matching order and nested route lists, end-to-end *)

PacletDirectoryLoad[FileNameDrop[DirectoryName[$InputFileName], -1]];
Needs["MaximilienTirard`APIRouter`"];
Get[FileNameJoin[{DirectoryName[$InputFileName], "HTTPTestHelpers.wl"}]];

jsonResponse[expr_] :=
  HTTPResponse[ExportString[expr, "RawJSON"], <|"ContentType" -> "application/json"|>]

getBody[router_, path_String] :=
  APIRouterTests`sendRequest[router,
    HTTPRequest["http://localhost" <> path, <|"Method" -> "GET"|>]]["Body"]

(* -- Specificity ordering ------------------------------------------------------ *)

(* The dynamic route is listed first; the literal route must still win. *)
orderRouter = APIRouter[{
  "/users/{id}" -> <|"GET" -> (jsonResponse[<|"route" -> "id", "id" -> #id|>] &)|>,
  "/users/me"   -> <|"GET" -> (jsonResponse[<|"route" -> "me"|>] &)|>
}];

VerificationTest[
  getBody[orderRouter, "/users/me"],
  <|"route" -> "me"|>,
  TestID -> "Routing-literal-segment-beats-dynamic-regardless-of-list-order"
]

VerificationTest[
  getBody[orderRouter, "/users/42"],
  <|"route" -> "id", "id" -> "42"|>,
  TestID -> "Routing-dynamic-route-still-matches-other-values"
]

(* -- Nested route lists -------------------------------------------------------- *)

(* A list on the right side mounts child routes under the prefix; "" is the prefix
   itself. *)
nestedRouter = APIRouter[{
  "/users" -> {
    ""              -> <|"GET" -> (jsonResponse[<|"route" -> "list"|>] &)|>,
    "/{id:Integer}" -> <|"GET" -> (jsonResponse[<|"route" -> "item", "id" -> #id|>] &)|>
  }
}];

VerificationTest[
  getBody[nestedRouter, #] & /@ {"/users", "/users/42"},
  {<|"route" -> "list"|>, <|"route" -> "item", "id" -> 42|>},
  TestID -> "Routing-child-list-mounted-under-prefix"
]

VerificationTest[
  getBody[
    APIRouter[{
      "/api" -> {
        "/users/{id:Integer}" -> {
          "/posts/{slug}" -> <|"GET" -> (jsonResponse[<|"id" -> #id, "slug" -> #slug|>] &)|>
        }
      }
    }],
    "/api/users/7/posts/hello"],
  <|"id" -> 7, "slug" -> "hello"|>,
  TestID -> "Routing-two-level-nesting-concatenates-full-path"
]

(* -- Combining route lists ----------------------------------------------------- *)

(* Route lists are plain lists: modules can export them and Join combines them. The
   combined router must match the same way as one list written out in full, so the
   literal route in the second list still beats the dynamic route in the first. *)
userRoutes = {
  "/users/{id}" -> <|"GET" -> (jsonResponse[<|"route" -> "user", "id" -> #id|>] &)|>
};
accountRoutes = {
  "/users/me" -> <|"GET" -> (jsonResponse[<|"route" -> "me"|>] &)|>,
  "/health"   -> <|"GET" -> (jsonResponse[<|"route" -> "health"|>] &)|>
};

VerificationTest[
  getBody[APIRouter[Join[userRoutes, accountRoutes]], #] & /@
    {"/users/42", "/users/me", "/health"},
  {<|"route" -> "user", "id" -> "42"|>, <|"route" -> "me"|>, <|"route" -> "health"|>},
  TestID -> "Routing-joined-route-lists-behave-as-one-list"
]
