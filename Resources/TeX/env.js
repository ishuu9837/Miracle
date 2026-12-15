var self=this, console={log:function(){},error:function(){}},location={href:"file:///engine/"};
var postMessage=function(a){self.out=a};
function initWasm(info,done){var m=new WebAssembly.Module(binary);var i=new WebAssembly.Instance(m,info); done(i,m);return i.exports}
function XMLHttpRequest(){
 this.open=function(method,path){this.name=path.split("/").pop()};
 this.send=function(){var data=fetchAsset(this.name);this.status=data?200:301;if(data)this.response=data.buffer};
 this.getResponseHeader=function(){return this.name}
}
