# APIRouter

Paclet `MaximilienTirard/APIRouter` (context ``MaximilienTirard`APIRouter` ``): a code-based route-table library for Wolfram Web Engine (WWE). `APIRouter[routes]` turns a WL list of `path -> <|method -> handler|>` rules into a `URLDispatcher` expression in the serving kernel. There is no build step and no generated file.

See README.md for usage and VISION.md for rationale and design decisions.

## Project Structure

```
Kernel/
  init.wl                Loader file: PackageInitialize (Structured Package Format)
  Usage.wl               Public symbols (PackageExported) and their usage messages
  Runtime.wl             APIOperation validation, return-value conversion, MethodDispatch
  Router.wl              APIRouter, APIRouterValidate: route table -> IR -> URLDispatcher
  OpenAPI.wl             OpenAPISpecification: route table -> OpenAPI 3.1 Association
  Errors.wl              Message registry + APIRouterError/APIRouterWarn helpers
Tests/
  RunTests.wl            Test runner (lists every .wlt file, including the example's)
  HTTPTestHelpers.wl     APIRouterTests`sendRequest: drive a dispatcher in a plain kernel
  Paclet.wlt             Paclet identity and public surface
  Router.wlt             Anchoring, path params, method dispatch, 405
  Routing.wlt            Specificity ordering, nested route lists, Join
  Responses.wlt          Return-value conversion
  Runtime.wlt            APIOperation query/body validation
  Validation.wlt         APIRouterValidate and the 500 fallback router
  OpenAPI.wlt            OpenAPI document skeleton
  OpenAPISchemas.wlt     OpenAPI query/body/response schemas
examples/simple-api/
  SimpleAPI/             Example project paclet (exports $Routes and $Router), with its own Tests/
  active/index.wl        Two-line WWE endpoint file (goes under the WWE Active root)
```

## How to Run

Run all tests (includes the example's tests):

```bash
wolframscript -file Tests/RunTests.wl
```

Try a router in a plain kernel:

```wl
PacletDirectoryLoad[{".", "examples/simple-api/SimpleAPI"}];
Needs["SimpleAPI`"];
GenerateHTTPResponse[SimpleAPI`$Router,
  <|"Method" -> "GET", "PathString" -> "/users/1"|>]
```

Integration: serve `examples/simple-api/active/index.wl` from a WWE Docker container whose kernels can load both paclets (see README.md, "Local Workflow").

## Architecture

1. **Flatten** (`Router.wl`, `flattenRoutes`): nested route list → flat IR of route items: one entry `<|"Path", "Segments", "Handlers"|>` per leaf route, and an `invalidRoute[path, item]` marker per table item that is not a route rule
2. **Validate** (`validateRouteItems`, checks in `routeItemFailures`, which `APIRouterValidate` also returns): Failures for invalid route items, duplicate paths, conflicting dynamic segment names, paths differing only in dynamic segment types, unknown types/methods, invalid handlers and malformed `APIOperation` specs
3. **Sort** (`sortEntries`): specificity order, independent of list order
4. **Generate** (`entryRule`): one anchored `RuleDelayed` per entry; the evaluated handler Association is injected with `With`; path-param coercion happens in the generated right side
5. **Runtime** (`Runtime.wl`, package-scoped `MethodDispatch`): reads `HTTPRequestData["Method"]`, returns 405 with `Allow` if unhandled, runs `APIOperation` validation, calls the handler, converts the return value

## Key Decisions — Do Not Revisit

- Routes are code: a WL list of rules `path -> <|method -> handler|>` or `path -> {childRules...}`. Rules, not an Association keyed by path, because duplicate Association keys silently overwrite earlier ones
- `APIRouter[routes]` builds the `URLDispatcher` as an expression in the serving kernel. No build step, no generated file, no `ToString`/`InputForm` serialisation, no runtime `Get` of handler files
- Nested child lists are concatenated onto the parent prefix; `""` is the prefix itself. Route lists are plain lists, so modules can export them and `Join` them
- IR is flat; validate, then sort, then generate
- Specificity order: segment by segment, a literal sorts before a dynamic segment, and a longer path before its own prefix. List order never changes matching
- One dynamic segment name per level among sibling paths; paths that differ only in dynamic segment types (`/x/{id:Integer}`, `/x/{id}`) are rejected as ambiguous
- Path param notation `{param}` / `{param:Type}`. Type vocabulary: String (default), Integer, Number, Boolean, UUID — curated, not full `Interpreter` forms
- `StartOfString` / `EndOfString` on every generated pattern (URLDispatcher matches by prefix otherwise)
- An invalid route table never yields a partial router: `APIRouter` issues one message per problem and returns a `URLDispatcher` that answers every request with a JSON 500. `APIRouterValidate[routes]` returns the same problems as Failures
- Method dispatch is package-scoped (``MaximilienTirard`APIRouter`PackageScope`MethodDispatch``); the public surface is `APIRouter`, `APIOperation`, `APIRouterValidate`, `OpenAPISpecification`
- No caching in APIRouter. Per-kernel reuse comes from `Needs` of the project paclet; `Once[...]` is the alternative for an inline route table in the endpoint file
- Recommended layout: a project paclet exporting `$Routes` and `$Router`, and a two-line endpoint file. Handler code lives outside the WWE Active root, because WWE serves any file under that root directly
- How paclets reach the serving kernel is a deployment concern, not part of APIRouter
- Strings returned by handlers are not converted (plain text vs JSON is ambiguous)

## Handlers, APIOperation, Return Values, OpenAPI

README.md documents these; read it before changing them. Details the README leaves out:

- Plain `Function` handlers always return 200 for an Association or List; only `APIOperation`'s `"Status"` changes it
- `Null` → 204 with no `Content-Type` header. A value `ExportString[..., "RawJSON"]` rejects → JSON 500 plus `APIRouter::badReturn`
- `Interpreter` type names in `"Query"`/`"Body"` must be in `$InterpreterTypes`
- OpenAPI `required`: plain-Association body fields are required unless `"Required" -> False` or a `"Default"` is given; direct `CompoundElement` fields are not required (Interpreter passes absent fields as `Missing["NoInput"]`). An unmapped type becomes `{}` with the type in `description`
- OpenAPI responses: success at `"Status"` (default 200; without `"Status"`, a declared 2xx replaces 200); 400/422 with the `errors` envelope schema only when `"Body"` or `"Query"` is present; 405 always

## Testing

- Test through public seams only: a request through a router, `APIRouterValidate[routes]`, or `OpenAPISpecification[routes, info]`. Do not test private helpers or the shape of generated patterns
- Send requests with ``APIRouterTests`sendRequest[dispatcher, HTTPRequest[...]]`` (`Tests/HTTPTestHelpers.wl`). Do not call `GenerateHTTPResponse[dispatcher, HTTPRequest[...]]` directly: on WL 15.0 it drops the request body. Response header keys come back lower-case
- Inside a `.wlt` run by `TestReport`, `$InputFileName` is the runner script; use `$TestFileName` for paths relative to the test file
- Add every new `.wlt` file to the list in `Tests/RunTests.wl`

## WL Conventions

- Kernel code uses the Structured Package Format (WL 15.0+): `Kernel/init.wl` calls `PackageInitialize`, which loads every other `.wl` file in `Kernel/`. No `BeginPackage`/`Begin` in source files. `PacletInfo.wl` maps the context to `init.wl` explicitly; do not add a `Kernel/APIRouter.wl`, which would take precedence over it
- Scopes: `PackageExported[sym]` for the public surface (in `Usage.wl`), `PackageScoped[sym]` for a symbol used by more than one file, nothing for symbols private to one file (each file has its own ``MaximilienTirard`APIRouter`<File>`Private` `` context). Each declaration goes on its own line next to the definition
- Functional style throughout; avoid mutation
- Build responses as `HTTPResponse[body, <|"StatusCode" -> s, "ContentType" -> type, "Headers" -> {name -> value, ...}|>]`. `HTTPResponse[status, body, headers]` is invalid: it does not evaluate to a response and is served as a 200 `text/plain` dump of the unevaluated expression
- `ExportString[expr, "RawJSON"]` for JSON bodies, with `"ContentType" -> "application/json"` in the metadata. `None` cannot be exported to JSON; use `Null` for JSON `null`
- For raw body access outside `APIOperation`: `ImportString[HTTPRequestData["Body"], "RawJSON"]`
- Internal fatal errors use `Throw`/`Catch` with tag ``MaximilienTirard`APIRouter`PackageScope`$APIRouterError``; `APIRouter` never lets the `Throw` escape
- All `Message` calls go through `APIRouterError` (fatal) or `APIRouterWarn` (non-fatal)

## Errors and Warnings Philosophy

Route-table problems are specific, actionable and name the offending path and method. Prefer failing loudly to serving a partial router. Validation runs before any rule is generated, so rule generation and method dispatch only see valid entries.

See `Kernel/Errors.wl` for the full message registry.

## Out of Scope (for now)

- File-based routing (users can write a generator that produces a route list)
- Caching across kernels or on disk
- How paclets are installed or loaded in the serving kernel
- 404 vs 405 distinction (currently 405 for a matched path with an unhandled method; an unmatched path gets the server's default response)
- `HTTPError`, a unified error envelope, dependencies/guards, middleware
