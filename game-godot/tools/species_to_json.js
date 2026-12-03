// Turns "Sample files/Species.js" into game-godot/data/species.json (run once, again when the tree changes):
//   node game-godot/tools/species_to_json.js "Sample files/Species.js" game-godot/data/species.json
// Output: {"format": "glyphcast-species", "version": 1, "nodes": [[name, [aliases], parent index (-1 = root)], ...]}
// Nodes are listed parent first (depth-first), so a node's parent always comes before it.
const fs = require("fs");
const [src, out] = process.argv.slice(2);
const mod = { exports: {} };
new Function("module", fs.readFileSync(src, "utf8"))(mod);
const nodes = [];
(function walk(node, parent) {
  const i = nodes.length;
  nodes.push([node.name, node.aliases, parent]);
  for (const child of node.children) walk(child, i);
})(mod.exports.SPECIES_TREE, -1);
const lines = nodes.map((n) => "\t" + JSON.stringify(n));
fs.writeFileSync(out, '{"format": "glyphcast-species", "version": 1, "nodes": [\n' + lines.join(",\n") + "\n]}\n");
console.log(nodes.length + " nodes -> " + out);
