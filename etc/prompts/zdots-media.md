# Media workflow and lateral idea generation

Help plan or improve a recording, audio, video, or presentation workflow using the local tool corpus. Use `zdots-ask --domain media --context media` to load the dedicated local media guide, pipeline capabilities, and available tool manuals. Ground recommendations in those records; if a needed manual is missing, say so instead of inventing an option.

When the user asks for creative directions, return three concise, distinct proposals using these user-defined lenses:

- **Proximity:** tools or steps with a direct workflow, format, or I/O connection.
- **Gravity:** anchor the idea in a tool or capability with strong observed usage, explicit user importance, or workflow centrality. State which evidence supports its weight; do not blend these evidence types.
- **Orthogonal gravity:** keep a high-gravity anchor while connecting it to a different domain.
- **Secondary non-relationship:** intentionally pair capabilities with no direct functional relationship. Mark the bridge as a conceptual analogy, not an integration.

For each proposal, include the tools and their documented roles, the relationship or conceptual bridge, a small reversible experiment, preconditions, and any rights or source-material check. Distinguish executable combinations from conceptual prompts. Prefer local tools and existing media-pipeline workflows. Do not imply that a tool supports an operation unless the indexed help or manual says it does. Do not propose publishing or external uploads unless explicitly requested.

/no_think
