# APIRouter — Vision

## Problem

Wolfram Web Engine (WWE) resolves a URL by walking up the request path under its Active
root, looking for an `index.{m,wl,mx,wxf}` endpoint file. Nested path parameters
(`/users/123/posts/456`) need handwritten `URLDispatcher` rules. For APIs with many
resources this means either a monolithic routing file or an ad-hoc mix of file routing and
manual dispatch.

Hand-written `URLDispatcher` rules have their own problems:

- patterns match by prefix unless anchored, so `/users` also answers `/users/42/anything`
- the position of a rule in the list decides which handler a URL reaches
- every handler parses its own request body and repeats `ExportString`/`Content-Type`
  boilerplate for JSON responses

An earlier approach generated the router from a file tree in a build step. That step
evaluated every handler file, so every Docker image build needed a licensed kernel. The
handler tree also conflicted with how WWE resolves URLs: any handler file placed under the
Active root can be requested directly.

## Solution

APIRouter is a code-based route-table library. The developer writes the route table as a
WL list; `APIRouter[routes]` builds a `URLDispatcher` expression in the serving kernel.
There is no build step, no generated file, no string serialisation of handlers and no
runtime `Get` of handler files.

```mermaid
flowchart LR
    subgraph Project["Project paclet"]
        RT["$Routes(route table)"]
        RO["$Router = APIRouter[$Routes]"]
    end
    subgraph APIRouter
        FL[Flatten nested routes]
        VA[Validate]
        SO[Sort by specificity]
        GE[Generate anchored rules]
        MD["MethodDispatch(private, per request)"]
    end
    EP["Endpoint file(Needs + $Router)"]
    RT --> FL --> VA --> SO --> GE --> RO
    EP --> RO
    RO --> MD
```

## Route Table

A list of rules. Each left side is a path string; each right side is either an Association
of HTTP method → handler (a leaf route) or a list of child rules mounted under the path.

```wl
{
  "/users" -> {
    ""              -> <|"GET" -> listUsers, "POST" -> createUser|>,
    "/me"           -> <|"GET" -> currentUser|>,
    "/{id:Integer}" -> <|"GET" -> getUser, "DELETE" -> deleteUser|>
  },
  "/health" -> <|"GET" -> (<|"status" -> "ok"|> &)|>
}
```

Rules rather than an Association keyed by path: duplicate Association keys silently
overwrite earlier ones, while rules keep order and let duplicates be reported. Rules
rather than a list of Associations: all per-method metadata lives in `APIOperation`, so a
route needs no path-level keys.

Child lists are plain WL lists. A module can export its routes and the top level can
`Join` them or mount them under a prefix. The nested table is flattened to one entry per
leaf route before anything else happens.

### Path Parameter Types

A curated set mapping to both WL string patterns and OpenAPI types:

| Annotation              | Matches                       | Coercion     | OpenAPI type              |
| ----------------------- | ----------------------------- | ------------ | ------------------------- |
| _(omitted)_ / `String`  | one or more non-`/` chars     | identity     | `string`                  |
| `Integer`               | digits                        | `FromDigits` | `integer`                 |
| `Number`                | optional `-`, digits, `.` part | `ToExpression` | `number`                |
| `Boolean`               | `true` or `false`             | `# === "true" &` | `boolean`             |
| `UUID`                  | 8-4-4-4-12 hex groups         | identity     | `string` + `format: uuid` |

Types restrict which URLs match a route and coerce the captured string before it reaches
the handler. They are not routing discriminators: sibling paths must use one dynamic
segment name per level, so `/users/{id:Integer}` and `/users/{name}` together are a route
error.

### Matching Order

Every generated pattern is anchored with `StartOfString` / `EndOfString`. Routes are sorted
by specificity: segment by segment, a literal sorts before a dynamic segment, and a longer
path sorts before its own prefix. `/users/me` therefore wins over `/users/{id}` wherever
either appears in the list.

## Handlers and APIOperation

A handler is a `Function`, a symbol, or `APIOperation[spec, fn]`. It receives one
Association of path params, coerced query params and the validated body (`#Body`).
`APIOperation` declares query params (curated types, `Restricted` ranges and enumerations,
defaults) and a JSON body spec (full `Interpreter` vocabulary). Invalid input is answered
with 422 (400 for an unparsable body) and the list of all errors, before the handler runs.

Return values are converted:

- Association or List → JSON, status from the spec's `"Status"` key (default 200)
- `Null` → 204
- `HTTPResponse` → unchanged
- anything else → 500 plus a logged `APIRouter::badReturn` message

Strings are not converted, because a String could be meant as plain text or as JSON.

A request with a method the route does not handle gets 405 with an `Allow` header.

## Validation and the 500 Fallback

Route problems are detected when the router is built: duplicate paths, conflicting
dynamic segment names, unknown types or methods, invalid handlers and malformed
`APIOperation` specs. `APIRouter` issues one message per problem (WWE writes it to the
kernel log) and returns a `URLDispatcher` that answers every request with a JSON 500. A
broken deploy fails loudly instead of serving part of the API.

`APIRouterValidate[routes]` runs the same checks and returns the problems as Failures, so
a notebook or CI job can assert that `APIRouterValidate[$Routes]` is `{}`.

## OpenAPI

`OpenAPISpecification[routes, info]` returns an OpenAPI 3.1 document as an Association,
from the same route table. Typed path params, query specs, body specs and declared
`"Responses"` become JSON Schema; APIRouter's own 400, 422 and 405 responses are added.
The document is served from an ordinary route; there is no router option for it.

## Project Layout and Per-Kernel Reuse

Observed WWE behaviour that shapes the layout:

- Endpoint files are re-`Get` on every request, with no caching
- Kernel state persists across `.wl` endpoint requests (per-request cleaning applies only
  to MSP/JSP pages)
- Each pool kernel holds its own state, and is recycled after `KernelAcquireLimit`
  requests (default 2000)
- Any file under the Active root can be requested directly

The recommended layout is a project paclet that exports `$Routes` and
`$Router = APIRouter[$Routes]`, stored outside the Active root, plus a two-line endpoint
file under the Active root:

```wl
Needs["MyAPI`"];
MyAPI`$Router
```

`Needs` loads the paclet once per kernel, so the router is built once per pool kernel and
the per-request `Get` only returns the existing `URLDispatcher`. For a small API whose
route table sits inline in the endpoint file, wrap `APIRouter[...]` in `Once[...]` for the
same effect. APIRouter has no cache of its own: router construction is cheap, and an
on-disk cache keyed on the held expression could serve a stale router across deploys.

The only deployment requirement is that `Needs` of APIRouter and of the project paclet
succeeds in the serving kernel. How that is arranged (paclets copied into the image,
`PacletDirectoryLoad` in the kernel initialisation code, ...) is outside APIRouter's scope.

## Testing

- `GenerateHTTPResponse[router, <|"Method" -> ..., "PathString" -> ..., "Body" -> ...|>]`
  runs the full router in a plain kernel: matching, ordering, method dispatch, validation
  and return-value conversion, without WWE
- `APIRouterValidate[$Routes]` in CI catches route conflicts before deploy
- WWE in Docker is the integration check against production behaviour

## Future Work

- Response handling: a `JSONResponse` helper; whether `"Responses"` specs also validate
  outgoing bodies
- `HTTPError`, a unified error envelope, and a mapping from `Failure` tags to HTTP statuses
- Dependencies and guards (load-by-id-or-404, current-user-or-401), modelled on FastAPI
- Middleware
- Proper 404 vs 405 distinction across all routes
- Catch-all path segments
