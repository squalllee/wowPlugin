// Runs tests/run_tests.lua with the Fengari Lua VM (for machines without a
// Lua interpreter). Requires: npm install fengari (any directory in NODE_PATH).
// Usage: node tests/run_fengari.js   (from the repository root)
const { lauxlib, lualib, lua, to_luastring } = require("fengari");

const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);

const rc = lauxlib.luaL_dofile(L, to_luastring("tests/run_tests.lua"));
if (rc !== 0) {
	console.error("Lua error: " + lua.lua_tojsstring(L, -1));
	process.exit(1);
}
process.exit(0);