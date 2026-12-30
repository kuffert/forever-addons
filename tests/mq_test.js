process.chdir(__dirname);
const fs = require("fs");
const run = require("./mq_load")();
console.log(run(fs.readFileSync("mq_spec.lua", "utf8")));
