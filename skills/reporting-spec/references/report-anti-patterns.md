# Report Specification Anti-Patterns

Check a report definition against each of these before handing it off.

- **The report that's actually a dashboard.** A live, unparameterized view
  rendered to PDF on demand — two people generate it five minutes apart and get
  different results with no explanation.
- **Client-supplied tenant scope.** Accepting a tenant id from the request under
  physical multi-tenancy. Tenant is a context fact, not a parameter.
- **Relative date ranges baked into evidence.** "Last 6 months" computed at
  generation time makes the report unreproducible.
- **Silent additivity error.** Summing a point-in-time balance across the
  report's periods and printing a meaningless total.
- **String-built SQL from a parameter.** Interpolating a filter value into the
  query instead of binding it — an injection vector at the export boundary.
- **Raw content leakage via CSV.** Adding "just one more column" that carries
  extracted document text, because CSV feels less risky than the UI.
