# Paperwork domain glossary

- **Document production** — The workflow that transforms a `spec.json` into HTML and, through browser rendering, PDF and PNG artifacts.
- **Preflight** — A no-final-artifact readiness assessment for document production. It validates input and runtime readiness, reports non-blocking observations, and performs Mermaid rendering in temporary storage.
- **Production result** — The structured account of document-production or preflight outcomes: artifact identities where applicable, stage status, diagnostics, observations, and failures.
- **Observation** — A non-blocking condition reported by preflight or document production. A missing referenced image is an observation because Paperwork intentionally renders a placeholder.
