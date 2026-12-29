process.chdir(__dirname);
const {lua,lauxlib,lualib,to_luastring,to_jsstring}=require("fengari");
const fs=require("fs");const L=lauxlib.luaL_newstate();lualib.luaL_openlibs(L);
function run(src,arg){if(lauxlib.luaL_loadstring(L,to_luastring(src))!==0||(arg&&lua.lua_pushstring(L,to_luastring(arg)),lua.lua_pcall(L,arg?1:0,0,0))!==0){console.log(to_jsstring(lua.lua_tostring(L,-1)));process.exit(1);}}
run(fs.readFileSync("mock.lua","utf8"));
run(fs.readFileSync("../SpiritSight/SpiritSight.lua","utf8"),"SpiritSight");
run(fs.readFileSync("test.lua","utf8"));
