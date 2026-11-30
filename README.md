# APIRouter

A route-table library for JSON APIs on Wolfram Web Engine (WWE).

You write the API as a WL list of `path -> <|method -> handler|>` rules. `APIRouter[routes]`
returns a standard `URLDispatcher`, built in the serving kernel. There is no build step and
no generated file.

The router:

- anchors every path pattern, so `/users` never matches `/users/42/anything`
- orders routes by specificity, so `/users/me` wins over `/users/{id}` whatever the list order
- takes typed path parameters (`{id:Integer}`) and passes them to the handler coerced
- dispatches on HTTP method and answers 405 with an `Allow` header for unhandled methods
- validates query parameters and JSON bodies declared with `APIOperation`
- converts handler return values to responses (Association/List → JSON, `Null` → 204)
- detects route conflicts when the router is built
- generates an OpenAPI 3.1 document from the same route table

Paclet: `MaximilienTirard/APIRouter`. Context: ``MaximilienTirard`APIRouter` ``.

## Quick Start

The recommended layout is a project paclet that exports its route table and its router,
plus a two-line WWE endpoint file. The complete version of this example is in
[`examples/simple-api`](examples/simple-api).

```
my-api/
  MyAPI/                    project paclet, outside the WWE Active root
    PacletInfo.wl
    Kernel/MyAPI.wl
    Tests/MyAPI.wlt
  active/
    api/index.wl            endpoint file, under the WWE Active root
```

`MyAPI/PacletInfo.wl`:

```wl
PacletObject[<|
  "Name"       -> "MyAPI",
  "Version"    -> "0.1.0",
  "Extensions" -> {{"Kernel", "Root" -> "Kernel", "Context" -> "MyAPI`"}}
|>]
```

`MyAPI/Kernel/MyAPI.wl`:

```wl
BeginPackage["MyAPI`", {"MaximilienTirard`APIRouter`"}]

$Routes::usage = "$Routes is the MyAPI route table.";
$Router::usage = "$Router is the URLDispatcher built from $Routes.";

Begin["`Private`"]

listUsers[params_Association] :=
  <|"page" -> params["page"], "users" -> {<|"id" -> 1, "name" -> "Alice"|>}|>

createUser[params_Association] :=
  <|"id" -> 2|> ~Join~ params["Body"]

getUser[params_Association] :=
  <|"id" -> params["id"], "name" -> "Alice"|>

deleteUser[params_Association] := Null

$Routes = {
  "/users" -> {
    "" -> <|
      "GET"  -> APIOperation[<|"Query" -> <|"page" -> "Integer" -> 1|>|>, listUsers],
      "POST" -> APIOperation[
        <|"Status" -> 201, "Body" -> <|"name" -> "String", "email" -> "EmailAddress"|>|>,
        createUser]
    |>,
    "/{id:Integer}" -> <|"GET" -> getUser, "DELETE" -> deleteUser|>
  }
};

$Router = APIRouter[$Routes];

End[]

EndPackage[]
```

`active/api/index.wl`:

```wl
Needs["MyAPI`"];
MyAPI`$Router
```

With this endpoint file, WWE serves `/api/users` and `/api/users/42`: the router matches
paths relative to the directory of the endpoint file.

`MyAPI/Tests/MyAPI.wlt`:

```wl
VerificationTest[APIRouterValidate[MyAPI`$Routes], {}, TestID -> "routes-valid"]

VerificationTest[
  GenerateHTTPResponse[MyAPI`$Router,
    <|"Method" -> "GET", "PathString" -> "/users/42"|>]["StatusCode"],
  200,
  TestID -> "get-user"
]
```

## Route Table

A route table is a list of rules. The left side is a path string. The right side is either

- an Association of HTTP method → handler (a leaf route), or
- a list of child rules, whose paths are appended to the parent path. A child path `""`
  is the parent path itself.

```wl
{
  "/users" -> {
    ""              -> <|"GET" -> listUsers, "POST" -> createUser|>,
    "/me"           -> <|"GET" -> currentUser|>,
    "/{id:Integer}" -> {
      ""       -> <|"GET" -> getUser, "PUT" -> updateUser, "DELETE" -> deleteUser|>,
      "/posts" -> <|"GET" -> listPosts|>
    }
  },
  "/health" -> <|"GET" -> (<|"status" -> "ok"|> &)|>
}
```

Route lists are plain lists: a module can export its own routes, and the top level can
`Join` them or mount them under a prefix (`"/admin" -> adminRoutes`).

Methods: `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS`.

### Path Parameters

`{name}` matches one path segment. `{name:Type}` restricts the match and coerces the value:

| Type                   | Matches                              | Handler receives |
| ---------------------- | ------------------------------------ | ---------------- |
| `String` (default)     | one or more characters other than `/` | String          |
| `Integer`              | digits                               | Integer          |
| `Number`               | optional `-`, digits, optional `.` part | Integer or Real |
| `Boolean`              | `true` or `false`                    | `True` / `False` |
| `UUID`                 | 8-4-4-4-12 hexadecimal groups        | String           |

`/users/{id:Integer}` does not match `/users/alice`. Types do not distinguish routes:
sibling paths must use one dynamic segment name per level, so `/users/{id:Integer}` and
`/users/{name}` in the same table are an error.

### Matching Order

Routes are sorted by specificity before matching. Comparing segment by segment, a literal
segment comes before a dynamic one, and a longer path comes before its own prefix. The
order of the list never changes which handler a URL reaches.

## Handlers

A handler is a `Function`, a function symbol, or `APIOperation[spec, fn]`. It is called
with one Association:

```wl
#id            (* path parameter "id", coerced to its declared type *)
#page          (* query parameter declared in APIOperation, coerced *)
#Body          (* JSON body validated by APIOperation *)
#Body["name"]  (* field of the body *)
```

Because handlers are ordinary functions, you can test one by calling it directly:
`getUser[<|"id" -> 42|>]`.

### Return Values

| Handler returns          | Response                                                          |
| ------------------------ | ----------------------------------------------------------------- |
| Association or List      | JSON, `application/json`, status from `"Status"` (default 200)    |
| `Null`                   | 204, empty body                                                   |
| `HTTPResponse[...]`      | unchanged                                                         |
| anything else            | JSON 500, and an `APIRouter::badReturn` message in the kernel log |

Strings are not converted, because a String could be meant as plain text or as JSON.
Return `HTTPResponse[string, <|"ContentType" -> ...|>]` instead. To answer with another
status, such as 404, return an `HTTPResponse`:

```wl
HTTPResponse[ExportString[<|"error" -> "Not found"|>, "RawJSON"],
  <|"StatusCode" -> 404, "ContentType" -> "application/json"|>]
```

## APIOperation

`APIOperation[spec, fn]` adds validation and metadata to a handler. All keys are optional.

```wl
APIOperation[
  <|"Query"  -> <|
      "page"  -> "Integer" -> 1,                                (* optional, default 1 *)
      "limit" -> Restricted["Integer", {1, 100}] -> 20,         (* range, default 20 *)
      "sort"  -> Restricted["String", {{"asc", "desc"}}] -> "asc" (* enumeration *)
    |>,
    "Body"   -> <|
      "name"  -> "String",
      "email" -> "EmailAddress",
      "age"   -> <|"Interpreter" -> "Integer", "Required" -> False|>
    |>,
    "Status" -> 201|>,
  createUser]
```

**`"Query"`** maps parameter names to specs:

```wl
"Integer"                              (* required *)
"Integer" -> 1                         (* optional, default 1 *)
Restricted["Integer", {1, 100}]        (* required, range *)
Restricted["String", {{"a", "b"}}]     (* required, enumeration *)
<|"Interpreter" -> "Integer", "Required" -> False, "Default" -> 1,
  "Help" -> "Page number"|>            (* Association form, as in APIFunction *)
```

**`"Body"`** is a spec for the JSON request body, using the full `Interpreter` vocabulary.
Either an Association of field specs (each a type or an Association with `"Interpreter"`,
`"Required"`, `"Default"`), or any `Interpreter` spec such as
`CompoundElement[<|"tags" -> RepeatingElement["String"]|>]`.

**`"Status"`** sets the status code of a JSON response built from the return value.

Invalid input is rejected before the handler runs, with 422 (400 if the body is not valid
JSON) and every error listed:

```json
{
	"errors": [
		{ "source": "query", "param": "limit", "message": "Enter a number between 1 and 100." },
		{ "source": "body", "param": "email", "message": "Enter a valid email address." }
	]
}
```

The keys `"Summary"`, `"Description"`, `"Tags"`, `"OperationId"`, `"Path"` (descriptions of
path parameters) and `"Responses"` only document the operation in OpenAPI.

## Route Validation

`APIRouter` checks the route table when it builds the router. It reports:

- duplicate paths (`/users/{id}` and `/users/{id:String}` count as the same path)
- different dynamic segment names at the same level among sibling paths
- paths that differ only in dynamic segment types (`/x/{id:Integer}` and `/x/{id}`),
  where list order would decide which one matches
- unknown path parameter types and unknown HTTP methods
- handlers that are not a `Function`, a user-defined symbol or an `APIOperation`
  (``System`` symbols such as `Null`, `None` or `True` are rejected)
- malformed `APIOperation` specs (unknown keys, a non-Association `"Query"`, a query
  parameter called `"Body"`, a query parameter spec not in one of the forms above or
  naming an unknown `Interpreter` type, a `"Body"` that is neither an Association of
  field specs nor an `Interpreter` spec, a `"Responses"` that is not an Association of
  status code → body spec or `Null`, a `"Status"` outside 100–599)

If there is any problem, `APIRouter` issues one `APIRouter::` message per problem (WWE
writes them to the kernel log) and returns a router that answers every request with a JSON
500. It never serves part of a broken route table.

`APIRouterValidate[routes]` runs the same checks and returns the problems as a list of
`Failure` objects, each with the offending `"Path"` and, where relevant, `"Method"`. An
empty list means the table is valid. Assert it in your tests:

```wl
VerificationTest[APIRouterValidate[MyAPI`$Routes], {}]
```

## OpenAPI

`OpenAPISpecification[routes, info]` returns an OpenAPI 3.1 document, as an Association,
from the same route table. Serve it from an ordinary route:

```wl
"/openapi.json" -> <|"GET" ->
  (OpenAPISpecification[$Routes, <|"title" -> "My API", "version" -> "1.0.0"|>] &)|>
```

The document contains:

- every path, in `{param}` form, with typed path parameters (`Integer` → `integer`,
  `UUID` → `string` with `format: uuid`, ...)
- query parameters with `required`, `default`, and `Restricted` ranges or enumerations as
  `minimum`/`maximum` or `enum`
- a JSON Schema request body from `"Body"`. String, Integer, Number, Boolean,
  EmailAddress, `Restricted`, `CompoundElement` and `RepeatingElement` are mapped; any
  other interpreter gets a permissive schema and an `APIRouter::unmappedInterpreter`
  warning
- the success response at `"Status"`, response schemas declared with
  `"Responses" -> <|status -> bodySpec|>` (documentation only; outgoing bodies are not
  checked), and APIRouter's own 400, 422 and 405 responses
- `"Summary"`, `"Description"`, `"Tags"` and `"OperationId"` from the operation spec

## Deploying on WWE

**Handler code goes outside the WWE Active root.** WWE serves any file under that root on
request, so only the endpoint file belongs there.

**The paclets must be loadable in the serving kernel.** `Needs["MaximilienTirard`APIRouter`"]`
and `Needs` of your project paclet must succeed in each WWE pool kernel. How that is
arranged — paclets installed in the image, `PacletDirectoryLoad` in the kernel
initialisation code, or otherwise — is a deployment decision outside APIRouter.

**The router is built once per kernel.** WWE re-reads the endpoint file on every request,
but `Needs` loads the project paclet only once per kernel, so each request reuses the
`URLDispatcher` already in `$Router`. Pool kernels each build their own router, and again
after WWE recycles a kernel.

For a small API you can put the route table inline in the endpoint file. Wrap it in
`Once` so the router is built once per kernel rather than once per request:

```wl
Needs["MaximilienTirard`APIRouter`"];
Once[APIRouter[{
  "/health" -> <|"GET" -> (<|"status" -> "ok"|> &)|>
}]]
```

## Local Workflow

**Plain kernel.** `GenerateHTTPResponse` runs a router without a server. Pass the request
as an Association of request properties:

```wl
PacletDirectoryLoad[{"path/to/APIRouter", "path/to/my-api/MyAPI"}];
Needs["MyAPI`"];

GenerateHTTPResponse[MyAPI`$Router,
  <|"Method" -> "POST", "PathString" -> "/users",
    "Body" -> "{\"name\": \"Carol\", \"email\": \"carol@example.com\"}"|>]
```

Use the Association form rather than `HTTPRequest[...]`: in Wolfram Language 15.0,
`GenerateHTTPResponse[dispatcher, HTTPRequest[...]]` drops the request body.

**WWE in Docker.** For integration checks, serve the endpoint file from a WWE container
whose kernels can load both paclets, and send requests with `curl`:

```bash
curl -i http://localhost:8080/api/users
curl -i -X POST -H "Content-Type: application/json" \
  -d '{"name": "Carol", "email": "carol@example.com"}' http://localhost:8080/api/users
curl -i -X DELETE http://localhost:8080/api/users/1
```

## Example

[`examples/simple-api`](examples/simple-api) is a complete project:

- `SimpleAPI/` — project paclet with nested routes, a typed path parameter, query and
  body validation, a 201 create, a `Null`-returning delete, a 404 via `HTTPResponse`, and
  the OpenAPI document at `/openapi.json`
- `SimpleAPI/Tests/SimpleAPI.wlt` — end-to-end tests through `$Router`, and
  `APIRouterValidate[$Routes] === {}`
- `active/index.wl` — the two-line endpoint file

## Development

Run the test suite, including the example's tests:

```bash
wolframscript -file Tests/RunTests.wl
```

See `CLAUDE.md` for the project structure and conventions, and `VISION.md` for the design
rationale.

## Not Yet Supported

- 404 vs 405 across all routes (an unmatched path gets the server's default response; a
  matched path with an unhandled method gets 405)
- `HTTPError`, a unified error envelope, dependencies and guards, middleware
- Catch-all path segments
