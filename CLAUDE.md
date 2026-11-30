# APIRouter

Paclet `MaximilienTirard/APIRouter` (context ``MaximilienTirard`APIRouter` ``): a
code-based route-table library for Wolfram Web Engine (WWE). `APIRouter[routes]` turns a
WL list of `path -> <|method -> handler|>` rules into a `URLDispatcher` expression in the
serving kernel. There is no build step and no generated file.

See README.md for usage and VISION.md for rationale and design decisions.

## Project Structure

```
PacletInfo.wl            Paclet manifest
Kernel/
  APIRouter.wl           Primary context: usage messages, APIOperation validation,
                         return-value conversion, private MethodDispatch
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
examples/
  simple-api/
    SimpleAPI/           Example project paclet (exports $Routes and $Router)
      PacletInfo.wl
      Kernel/SimpleAPI.wl
      Tests/SimpleAPI.wlt
    active/
      index.wl           Two-line WWE endpoint file (goes under the WWE Active root)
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

Integration: serve `examples/simple-api/active/index.wl` from a WWE Docker container
whose kernels can load both paclets (see README.md, "Local Workflow").

## Architecture

1. **Flatten** (`Router.wl`, `flattenRoutes`): nested route list → flat IR of route
   items: one entry `<|"Path", "Segments", "Handlers"|>` per leaf route, and an
   `invalidRoute[path, item]` marker per table item that is not a route rule
2. **Validate** (`validateRouteItems`, checks in `routeItemFailures`, which
   `APIRouterValidate` also returns): Failures for invalid route items, duplicate
   paths, conflicting dynamic segment names, paths differing only in dynamic segment
   types, unknown types/methods, invalid handlers and malformed `APIOperation` specs
3. **Sort** (`sortEntries`): specificity order, independent of list order
4. **Generate** (`entryRule`): one anchored `RuleDelayed` per entry; the evaluated
   handler Association is injected with `With`; path-param coercion happens in the
   generated right side
5. **Runtime** (`APIRouter.wl`, private `MethodDispatch`): reads
   `HTTPRequestData["Method"]`, returns 405 with `Allow` if unhandled, runs
   `APIOperation` validation, calls the handler, converts the return value

## Key Decisions — Do Not Revisit

- Routes are code: a WL list of rules `path -> <|method -> handler|>` or
  `path -> {childRules...}`. Rules, not an Association keyed by path, because duplicate
  Association keys silently overwrite earlier ones
- `APIRouter[routes]` builds the `URLDispatcher` as an expression in the serving kernel.
  No build step, no generated file, no `ToString`/`InputForm` serialisation, no runtime
  `Get` of handler files
- Nested child lists are concatenated onto the parent prefix; `""` is the prefix itself.
  Route lists are plain lists, so modules can export them and `Join` them
- IR is flat; validate, then sort, then generate
- Specificity order: segment by segment, a literal sorts before a dynamic segment, and a
  longer path before its own prefix. List order never changes matching
- One dynamic segment name per level among sibling paths; paths that differ only in
  dynamic segment types (`/x/{id:Integer}`, `/x/{id}`) are rejected as ambiguous
- Path param notation `{param}` / `{param:Type}`. Type vocabulary: String (default),
  Integer, Number, Boolean, UUID — curated, not full `Interpreter` forms
- `StartOfString` / `EndOfString` on every generated pattern (URLDispatcher matches by
  prefix otherwise)
- An invalid route table never yields a partial router: `APIRouter` issues one message per
  problem and returns a `URLDispatcher` that answers every request with a JSON 500.
  `APIRouterValidate[routes]` returns the same problems as Failures
- Method dispatch is private (``MaximilienTirard`APIRouter`Private`MethodDispatch``);
  the public surface is `APIRouter`, `APIOperation`, `APIRouterValidate`,
  `OpenAPISpecification`
- No caching in APIRouter. Per-kernel reuse comes from `Needs` of the project paclet;
  `Once[...]` is the alternative for an inline route table in the endpoint file
- Recommended layout: a project paclet exporting `$Routes` and `$Router`, and a two-line
  endpoint file. Handler code lives outside the WWE Active root, because WWE serves any
  file under that root directly
- How paclets reach the serving kernel is a deployment concern, not part of APIRouter
- Strings returned by handlers are not converted (plain text vs JSON is ambiguous)

## Handlers

A handler is a `Function`, a user-defined symbol (not a ``System`` symbol such as `Null`),
or `APIOperation[spec, fn]` with `fn` one of those. It receives one Association: path
params (coerced), coerced query params, and the validated body under `"Body"`. Test one in isolation by calling it with an Association:
`handler[<|"id" -> 42|>]`.

## APIOperation

`APIOperation[spec, fn]` wraps a handler with a validation spec. `spec` is an Association:

```wl
APIOperation[
  <|"Query"  -> <|queryParamName -> queryParamSpec, ...|>,
    "Body"   -> bodySpec,
    "Status" -> 201|>,
  Function[...]]
```

All keys are optional; `APIOperation[<||>, fn]` is valid. `"Status"` sets the status of a
JSON response built from an Association or List return value (default 200). The keys
`"Summary"`, `"Description"`, `"Tags"`, `"OperationId"`, `"Path"` (path-param descriptions)
and `"Responses"` are OpenAPI metadata, ignored at request time. Any other key is a route
validation error, as are `"Query"`, `"Body"` and `"Responses"` values outside the forms
below. `Interpreter` type names must be in `$InterpreterTypes`.

**Query param spec forms** (curated vocab + `Restricted`; values are always URL strings):

```wl
"Integer"                             (* required *)
"Integer" -> 1                        (* optional, default 1 *)
Restricted["Integer", {1, 100}]       (* required, range-restricted *)
Restricted["String", {{"a", "b"}}]    (* required, enum-restricted *)
Restricted["Integer", {1,100}] -> 20  (* optional restricted with default *)
<|"Interpreter" -> "Integer",
  "Required"    -> False,
  "Default"     -> 1,
  "Help"        -> "Page number"|>    (* association form, mirrors APIFunction *)
```

Coerced query params are merged into the params Association alongside path params.
`"Body"` is reserved and cannot be a query param name.

**Body spec forms** (full `Interpreter`; body is already parsed JSON):

```wl
(* Plain Association — extended form, supports per-field Required/Default *)
<|"name"  -> "String",
  "email" -> "EmailAddress",
  "age"   -> <|"Interpreter" -> "Integer", "Required" -> False|>|>

(* Direct Interpreter spec — arbitrary nesting *)
CompoundElement[<|
  "name"  -> "String",
  "tags"  -> RepeatingElement["String"],
  "addr"  -> CompoundElement[<|"city" -> "String"|>]
|>]
```

**Named slot access:**

```wl
#id          (* path param "id" *)
#page        (* coerced query param "page" *)
#Body        (* validated body association *)
#Body["name"] (* field within body *)
```

**Validation errors** return 422 (or 400 for unparsable JSON body) with a list of all errors:

```json
{
	"errors": [
		{ "source": "query", "param": "page", "message": "..." },
		{ "source": "body", "param": "email", "message": "..." }
	]
}
```

## Handler Return Values

The router converts what a handler returns:

- Association or List → JSON body, `application/json`, status from the operation spec's
  `"Status"` key (default 200; plain `Function` handlers always 200)
- `Null` → 204, empty body, no `Content-Type` header
- valid `HTTPResponse` → passed through unchanged
- anything else (including a String, or a value `ExportString[..., "RawJSON"]` rejects)
  → JSON 500 plus an `APIRouter::badReturn` warning. Strings are not converted because
  they could be plain text or JSON; wrap them in `HTTPResponse` yourself

## OpenAPI

`OpenAPISpecification[routes, info]` maps the same route table to an OpenAPI 3.1 document.
It is served as an ordinary route whose handler returns it; there is no router option.

- Paths in `{param}` form; typed path params map to `integer`, `number`, `boolean`,
  `string` (+ `format: uuid`)
- `"Query"` specs → `in: query` parameters (`required`, `default`, `Restricted` →
  `minimum`/`maximum` or `enum`, `"Help"` → `description`)
- `"Body"` → `requestBody` JSON Schema. Mapped Interpreter types: String, Integer, Number,
  Boolean, EmailAddress (`format: email`), `Restricted`, `CompoundElement` (object),
  `RepeatingElement` (array). Plain-Association fields are `required` unless
  `"Required" -> False` or a `"Default"` is given; direct `CompoundElement` fields are not
  required (Interpreter passes absent fields as `Missing["NoInput"]`). Any other type →
  `{}` with the type in `description`, plus an `APIRouter::unmappedInterpreter` warning
- `"Responses" -> <|status -> bodySpec|>` → response schemas (`Null` for no body);
  documentation only, outgoing bodies are not checked
- success response at `"Status"` (default 200; without `"Status"`, a declared 2xx replaces
  200); 400/422 with the `errors` envelope schema when `"Body"`/`"Query"` is present; 405 always

## Testing

- Test through public seams only: a request through a router, `APIRouterValidate[routes]`,
  or `OpenAPISpecification[routes, info]`. Do not test private helpers or the shape of
  generated patterns
- Send requests with ``APIRouterTests`sendRequest[dispatcher, HTTPRequest[...]]``
  (`Tests/HTTPTestHelpers.wl`). Do not call `GenerateHTTPResponse[dispatcher, HTTPRequest[...]]`
  directly: on WL 15.0 it drops the request body. Response header keys come back lower-case
- Inside a `.wlt` run by `TestReport`, `$InputFileName` is the runner script; use
  `$TestFileName` for paths relative to the test file
- Add every new `.wlt` file to the list in `Tests/RunTests.wl`

## WL Conventions

- Functional style throughout; avoid mutation
- Build responses as `HTTPResponse[body, <|"StatusCode" -> s, "ContentType" -> type, "Headers" -> {name -> value, ...}|>]`.
  `HTTPResponse[status, body, headers]` is invalid: it does not evaluate to a response and is
  served as a 200 `text/plain` dump of the unevaluated expression
- `ExportString[expr, "RawJSON"]` for JSON bodies, with `"ContentType" -> "application/json"`
  in the metadata. `None` cannot be exported to JSON; use `Null` for JSON `null`
- For raw body access outside `APIOperation`: `ImportString[HTTPRequestData["Body"], "RawJSON"]`
- Internal fatal errors use `Throw`/`Catch` with tag
  ``MaximilienTirard`APIRouter`Private`$APIRouterError``; `APIRouter` never lets the
  `Throw` escape
- All `Message` calls go through `APIRouterError` (fatal) or `APIRouterWarn` (non-fatal)

## Errors and Warnings Philosophy

Route-table problems are specific, actionable and name the offending path and method.
Prefer failing loudly to serving a partial router. Validation runs before any rule is
generated, so rule generation and method dispatch only see valid entries.

See `Kernel/Errors.wl` for the full message registry.

## Out of Scope (for now)

- File-based routing (users can write a generator that produces a route list)
- Caching across kernels or on disk
- How paclets are installed or loaded in the serving kernel
- 404 vs 405 distinction (currently 405 for a matched path with an unhandled method;
  an unmatched path gets the server's default response)
- `HTTPError`, a unified error envelope, dependencies/guards, middleware
