process.chdir(__dirname);
const {lua,lauxlib,lualib,to_luastring,to_jsstring}=require("fengari");
const fs=require("fs");const L=lauxlib.luaL_newstate();lualib.luaL_openlibs(L);
const dir="../TotemCross/";
function run(src){if(lauxlib.luaL_loadstring(L,to_luastring(src))!==0||lua.lua_pcall(L,0,0,0)!==0){console.log(to_jsstring(lua.lua_tostring(L,-1)));process.exit(1);}}
const q=s=>"[==["+s+"]==]";
run(fs.readFileSync("tc_mock.lua","utf8"));
for(const f of ["Data.lua","TotemCross.lua","Cooldown.lua","Storm.lua","Maelstrom.lua","Discharge.lua","Windfury.lua","Wolf.lua","Procs.lua","FireNova.lua","Shocks.lua","StrikeDebuff.lua","Options.lua","ProcsOptions.lua"]) run(`assert(load(${q(fs.readFileSync(dir+f,"utf8"))},"@${f}"))("TotemCross",NS)`);
run(`FIGHTS=assert(load(${q(fs.readFileSync("tc_fight.lua","utf8"))}))()`);
run(fs.readFileSync("tc_spec.lua","utf8"));
