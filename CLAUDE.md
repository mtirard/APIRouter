# Herald

Build-time WL tool: compiles a file-based API directory structure (with `[param]`
wildcards) into a self-contained `URLDispatcher` expression for Wolfram Web Engine.

See VISION.md for full rationale and design decisions.

## Project Structure

```
PacletInfo.wl            Paclet manifest
Kernel/
  APIRouter.wl           Primary context: APIOperation, private MethodDispatch
  Router.wl              APIRouter[routes]: route table -> URLDispatcher expression
  Errors.wl              Message definitions + APIRouterError/APIRouterWarn helpers
Tests/
  RunTests.wl            Test runner
  Paclet.wlt             Paclet identity and public surface
  Router.wlt             APIRouter end-to-end tests via GenerateHTTPResponse
  Runtime.wlt            Method dispatch / APIOperation validation tests
  HTTPTestHelpers.wl     sendRequest helper for end-to-end tests
examples/
  simple-api/
    index.wl             WWE endpoint file with an inline route table
```

## How to Run

Run all tests:

```bash
wolframscript -file Tests/RunTests.wl
```

Serve locally (run in a WL session):

```wl
PacletInstall["Wolfram/WebServer"]
Needs["Wolfram`WebServer`"]
WebServer`StartWebServer["DocumentRoot" -> "examples/simple-api", "Port" -> 8080]
```

Test manually:

```bash
curl http://localhost:8080/users
curl http://localhost:8080/users/42
curl -X DELETE http://localhost:8080/users/42
```

## Architecture

1. **FileScanner** (`Kernel/FileScanner.wl`): walks the `api/` tree, finds `index.wl`
   and `[param].wl` files, evaluates each handler file (`Get`), produces IR
2. **Compiler** (`Kernel/Compiler.wl`): converts flat IR into a URLDispatcher WL code
   string, serializing inlined handler Associations via `ToString[..., InputForm]`
3. **Runtime** (`Kernel/Herald.wl`): ``Herald`MethodDispatch`` — reads
   `HTTPRequestData["Method"]`, dispatches to the right handler, returns 405 otherwise

## Key Decisions — Do Not Revisit

- IR is always `Route[pathString, handlersAssociation]` — one form, handlers always
  inlined (evaluated at build time, never at request time)
- Handler files `Get`'d at build time; their return value (an Association) is serialized
  into `_router.wl` via `ToString[..., InputForm]`
- One dynamic segment per path level — two at the same level is a build-time error
- Path param notation: `[param]` in filenames, `{param}` or `{param:Type}` in path
  strings; **no type annotation in filenames** (colons forbidden on macOS/Windows)
- Type vocabulary: String (default), Integer, Number, Boolean, UUID — curated enum,
  not full `Interpreter` forms
- `StartOfString` / `EndOfString` on every generated pattern (URLDispatcher is
  prefix-match by default — this is the most common URLDispatcher foot gun)
- Pattern variable names in generated code match param names directly (e.g. `id`, `postId`)
- Flat IR — not nested
- One handler file per route; method dispatch by Association key
- Generated URLDispatcher depends only on ``Herald`MethodDispatch`` at runtime

## Handler File Contract

A handler file must:

- Evaluate (via `Get`) to an Association with HTTP method strings as keys
- Each value must be a `Function[...]`, a named function symbol, or `Endpoint[spec, fn]`
- Handler receives one Association argument; access fields via named slots: `#id`, `#page`, `#Body`
- **No top-level side effects** — no assignments, no `f[x_] :=` at file scope
- Test a handler in isolation: `Get["api/users/[id].wl"]["GET"][<|"id" -> "42"|>]`

## Endpoint

`Endpoint[spec, fn]` wraps a handler with a validation spec. `spec` is an Association:

```wl
Endpoint[
  <|"Query" -> <|queryParamName -> queryParamSpec, ...|>,
    "Body"  -> bodySpec|>,
  Function[...]]
```

Both `"Query"` and `"Body"` are optional. `Endpoint[<||>, fn]` is valid.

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

The validated body is available as `#Body` (PascalCase, reserved slot name).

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

`OpenAPISpecification[routes, info]` maps the same route table to an OpenAPI 3.1 document:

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

## WL Conventions

- Functional style throughout; avoid mutation
- Build responses as `HTTPResponse[body, <|"StatusCode" -> s, "ContentType" -> type, "Headers" -> {name -> value, ...}|>]`.
  `HTTPResponse[status, body, headers]` is invalid: it does not evaluate to a response and is
  served as a 200 `text/plain` dump of the unevaluated expression
- `ExportString[expr, "RawJSON"]` for JSON bodies, with `"ContentType" -> "application/json"`
  in the metadata. `None` cannot be exported to JSON; use `Null` for JSON `null`
- Test a dispatcher end to end in a plain kernel with `HeraldTests`sendRequest[dispatcher, HTTPRequest[...]]`
  (`Tests/HTTPTestHelpers.wl`). Do not call `GenerateHTTPResponse[dispatcher, HTTPRequest[...]]`
  directly: it drops the request body
- For raw body access outside `Endpoint`: `ImportString[HTTPRequestData["Body"], "RawJSON"]`
- Error handling in build step uses `Throw`/`Catch` with tag ``Herald`Private`$HeraldError``
- All `Message` calls go through `HeraldError` (fatal) or `HeraldWarn` (non-fatal)

## Errors and Warnings Philosophy

Build-time errors should be specific, actionable, and point to the offending file/path.
Prefer failing loudly to silently producing a broken router. The compiler is the last
line of defence — validate the IR before generating code.

See `Kernel/Errors.wl` for the full message registry.

## Out of Scope (for now)

- Watch mode
- 404 vs 405 distinction (currently always 405 for wrong method)
- Type annotations in filenames
