process.chdir(__dirname);
const fs=require("fs");
const run=require("./cr_load")();
run(fs.readFileSync("cr_spec.lua","utf8"));
