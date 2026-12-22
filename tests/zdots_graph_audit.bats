#!/usr/bin/env bats
# tests/zdots_graph_audit.bats — PVL-009 AC #2: cross-module Ruby constant-receiver
# edges (e.g. Zdots::AI.assert_local! across reopened module namespaces) are
# reconciled cleanly into graphify-out/graph.json for zdots-graph-audit.

setup() {
  load "setup.bash"
  setup_environment
  ROOT="$REPO_ROOT"
  TMP_DIR="$(mktemp -d)"
}

teardown() {
  rm -rf "$TMP_DIR"
}

@test "zdots-graph-ruby-edges recovers Zdots::AI singleton edges dropped across reopened modules" {
  mkdir -p "$TMP_DIR/lib/zdots/ai" "$TMP_DIR/graphify-out"
  cp "$ROOT/lib/zdots/ai/client.rb" "$TMP_DIR/lib/zdots/ai/client.rb"
  cp "$ROOT/lib/zdots/ai/pipeline.rb" "$TMP_DIR/lib/zdots/ai/pipeline.rb"

  local pybin
  pybin="$(head -n1 "$(command -v graphify)" | sed 's/^#!//')"
  "$pybin" -c '
import json, pathlib, sys, graphify.extract as ex
root = pathlib.Path(sys.argv[1])
res = ex.extract([root / "lib/zdots/ai/client.rb", root / "lib/zdots/ai/pipeline.rb"])
# Normalize source_file to repo-relative paths as graphify build does
nodes = []
for n in res["nodes"]:
    n = dict(n)
    sf = str(n.get("source_file", ""))
    if sf.startswith(str(root) + "/"):
        n["source_file"] = sf[len(str(root)) + 1:]
    nodes.append(n)
links = []
for e in res["edges"]:
    e = dict(e)
    sf = str(e.get("source_file", ""))
    if sf.startswith(str(root) + "/"):
        e["source_file"] = sf[len(str(root)) + 1:]
    links.append(e)
(root / "graphify-out/graph.json").write_text(json.dumps({"nodes": nodes, "links": links}))
' "$TMP_DIR"

  run "$ROOT/libexec/zdots-graph-ruby-edges" --root "$TMP_DIR" --graph "graphify-out/graph.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"added=3"* ]]

  run "$ROOT/libexec/zdots-graph-ruby-edges" --root "$TMP_DIR" --graph "graphify-out/graph.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"added=0"* ]]

  run python3 -c '
import json, sys
g = json.load(open(sys.argv[1]))
edges = {(e["source"], e["target"], e.get("_origin")) for e in g["links"] if e.get("relation") == "calls"}
ids = {n["label"]: n["id"] for n in g["nodes"] if n.get("label")}
assert (ids[".gate()"], ids[".assert_local!()"], "ast_prism") in edges
assert (ids[".infer()"], ids[".client()"], "ast_prism") in edges
assert (ids[".vectorize()"], ids[".embed_client()"], "ast_prism") in edges
print("recovered-ok")
' "$TMP_DIR/graphify-out/graph.json"
  [ "$status" -eq 0 ]
  [[ "$output" == *"recovered-ok"* ]]
}

@test "zdots-graph-audit --no-build passes with 0 warnings and 0 failures" {
  run "$ROOT/bin/zdots-graph-audit" --no-build
  [ "$status" -eq 0 ]
  [[ "$output" == *"0 warn"* ]]
  [[ "$output" == *"0 fail"* ]]
}
