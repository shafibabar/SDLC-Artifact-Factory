# What jsdom Cannot Test

Self-contained. Use when a component test cannot show something, before faking your way around it. Component tests run in jsdom (product owner, 2026-11-29); everything below goes to the real-browser tests in `react-e2e-testing`, and the component test states that it does not cover it. "Seen" means run in the lab on 2026-11-29; the rest is from jsdom's and the libraries' documentation.

| jsdom cannot | Because | So |
|---|---|---|
| Measure colour contrast or colour-only links | No computed colours; axe returns "incomplete" (seen) | Browser scan |
| Measure target size, overlap, visibility by layout, scroll position | No layout: sizes and positions are dummy values; axe's target-size passed an 8 px button (seen) | Browser scan; a browser journey |
| Show which rows a virtualised list renders | Virtualisation reads element sizes, which are zero | Test the row component and the data here; the scrolling list in the browser |
| Draw canvas, SVG layout or WebGL (graphs, charts) | Canvas needs an optional native package; WebGL is absent | Test the data a chart is given here; the drawing in the browser (or a visual baseline there) |
| Navigate for real (a full page load, a form's default submission) | Navigation is not implemented | Assert the router's location or the prevented default here; real navigation in the browser |
| Load a federated remote (Module Federation) | Remote entry points do not resolve in Vitest | Test each remote alone against the shell's context type (`./layers-and-homes.md`); composition in the browser |
| Run real workers, service workers, media, clipboard and file pickers faithfully | Missing or partial | Fake the edge in `src/test/` (`./mock-boundary-and-msw.md`); the real thing in the browser |
| Provide `IntersectionObserver`, `ResizeObserver`, `matchMedia`, `scrollTo` | Not implemented | A small stand-in installed by the setup file; behaviour that needs real values goes to the browser |
| Tell whether CSS hides something (`display` from a stylesheet, media queries) | Stylesheets are not applied the way a browser applies them | Assert roles and attributes here; visual state in the browser |
| Prove focus is visible (a focus ring) | No rendering | Browser scan or a visual check |
| Check a real screen reader's announcement | No assistive technology | Manual pass (`uat-plan`) |

## How to say it in a test plan or answer

"This component test covers <states and interactions>. It cannot cover <item> because jsdom has no <layout / colours / navigation …>; `react-e2e-testing` covers it in a real browser." Never fake a layout value to make a jsdom test pass (stubbing `getBoundingClientRect` to make virtualised rows appear tests the stub, not the list).
