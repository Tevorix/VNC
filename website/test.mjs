import assert from "node:assert/strict";
import app from "./worker.js";
const get=(path,env={},method="GET")=>app.fetch(new Request("https://vnc.tevorixlabs.com"+path,{method}),env);
const repo={REPOSITORY:"example/tevorix-vnc"};
const release={...repo,RELEASE_TAG:"v1.0.0",MAC_ASSET:"Tevorix-VNC.dmg",SOURCE_ASSET:"source.tar.gz",MAC_LABEL:"Apple Silicon · macOS 15+"};
const before=await (await get("/")).text();
assert.match(before,/Tevorix VNC/);
assert(!before.includes("github.com/"));
assert.match(await (await get("/",repo)).text(),/Build from source/);
assert.match(await (await get("/",release)).text(),/Download for Mac/);
for (const env of [{},repo,{...release,SOURCE_ASSET:""},{...release,MAC_ASSET:"../other.zip"},{...release,REPOSITORY:"example/foo?x"}]) {
  assert.equal((await get("/download",env)).status,404);
}
for(const [path,name] of [["/download",release.MAC_ASSET],["/source",release.SOURCE_ASSET]]){
  const res=await get(path,release);
  assert.equal(res.status,302);
  assert.equal(res.headers.get("Location"),"https://github.com/example/tevorix-vnc/releases/download/v1.0.0/"+name);
}
for(const path of ["/mark.webp","/icon.webp","/favicon.ico"]){
  const res=await get(path);
  assert.equal(res.headers.get("content-type"),"image/webp");
  assert.equal(Buffer.from(await res.arrayBuffer()).toString("ascii",8,12),"WEBP");
}
assert.equal((await get("/foo")).status,404);
assert.equal((await get("/",repo,"POST")).status,405);
assert.equal(await (await get("/",repo,"HEAD")).text(),"");
assert(!(await (await get("/",{...release,MAC_LABEL:"<script>"})).text()).includes("<script>"));
console.log("Passed preview, source, release, assets, escaping and route checks.");
