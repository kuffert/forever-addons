// Loads the stand-in and then MiniQ, in the order its toc lists the files.
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require("fengari");
const fs = require("fs"), path = require("path");
module.exports = function () {
  const L = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(L);
  function run(src) {
    if (lauxlib.luaL_loadstring(L, to_luastring(src)) !== 0 || lua.lua_pcall(L, 0, 1, 0) !== 0) {
      console.log(to_jsstring(lua.lua_tostring(L, -1)));
      process.exit(1);
    }
    const out = lua.lua_isstring(L, -1) ? to_jsstring(lua.lua_tostring(L, -1)) : undefined;
    lua.lua_pop(L, 1);
    return out;
  }
  const q = s => "[==[" + s + "]==]";
  run(fs.readFileSync(path.join(__dirname, "mq_mock.lua"), "utf8"));
  const dir = path.join(__dirname, "../MiniQ");
  const files = fs.readFileSync(path.join(dir, "MiniQ.toc"), "utf8").split(/\r?\n/).map(l => l.trim()).filter(l => l && !l.startsWith("#"));
  for (const f of files) run(`assert(load(${q(fs.readFileSync(path.join(dir, f), "utf8"))},"@${f}"))("MiniQ",NS)`);
  return run;
};
