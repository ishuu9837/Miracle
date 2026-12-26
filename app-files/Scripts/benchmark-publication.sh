#!/bin/bash
set -euo pipefail
outer=$(getconf DARWIN_USER_TEMP_DIR)
[[ "$outer" == /var/folders/*/T/ || "$outer" == /private/var/folders/*/T/ ]] || exit 91
T=$(mktemp -d "${outer}miracle-io.XXXXXXXX")
[[ -O "$T" && ! -L "$T" && "$T" == "$outer"miracle-io.* ]] || exit 92
trap 'rm -rf -- "$T"' EXIT
mkdir "$T"/{home,tmp,cache}
export TMPDIR="$T/tmp/" HOME="$T/home" CFFIXED_USER_HOME="$T/home" CLANG_MODULE_CACHE_PATH="$T/cache"
git show 8406374:Core/Output/OutputResolver.swift | sed -e 's/struct OutputResolver/struct Legacy/' -e '/try FileManager.default.copyItem/i\
        let copyStart = now()
' -e '/let values = try staging/i\
        times.copy += now() - copyStart
' > "$T/Legacy.swift"
for f in StagingLog BatchCommit OutputIdentity CommitJournal OutputResolver; do
 cat "Core/Output/$f.swift" > "$T/$f.swift"
done
cd "$T"
sed -i '' '/let src = openat/i\
            let start = now()\
            defer { times.copy += now() - start }
' BatchCommit.swift
sed -i '' '/guard let first = try parent.info/i\
        let start = now()\
        defer { times.hash += now() - start }
' OutputIdentity.swift
cat > io.c <<'C'
#include <libproc.h>
#include <sys/resource.h>
#include <unistd.h>
long long usagebytes(int writeflag) {
    struct rusage_info_v4 info;
    if(proc_pid_rusage(getpid(),RUSAGE_INFO_V4,(rusage_info_t *)&info)) return -1;
    return writeflag?info.ri_diskio_byteswritten:info.ri_diskio_bytesread;
}
C
cat > main.swift <<'SWIFT'
import Foundation
import Darwin
@_silgen_name("usagebytes") func usagebytes(_ flag:Int32) -> Int64
enum AppError:Error { case engine(String) }
final class Timings { var copy:UInt64=0; var hash:UInt64=0 }
let times = Timings()
func now()->UInt64 {DispatchTime.now().uptimeNanoseconds}
let fm=FileManager.default
let base=URL(fileURLWithPath:fm.currentDirectoryPath)
precondition(base.lastPathComponent.hasPrefix("miracle-io.") && base.deletingLastPathComponent().lastPathComponent=="T")
print("fixture,trial,variant,wall_ms,copy_ms,hash_ms,read_bytes,write_bytes")
for (label,count,size) in [("100x64KiB",100,65536),("2GiB",1,2147483648)] {
 let src=base.appendingPathComponent(label)
 try fm.createDirectory(at:src,withIntermediateDirectories:false)
 var urls=[URL]()
 var bytes=Data(count:min(1<<22,size))
 for i in 0..<count {
    let url=src.appendingPathComponent("f\(i)")
    precondition(fm.createFile(atPath:url.path,contents:nil))
    let h=try FileHandle(forWritingTo:url)
    for _ in 0..<(size/bytes.count) {
       bytes.withUnsafeMutableBytes{ (p:UnsafeMutableRawBufferPointer) in arc4random_buf(p.baseAddress!,p.count) }
       try h.write(contentsOf:bytes)
    }
    try h.synchronize();try h.close();urls.append(url)
 }
 for trial in 1...3 {
   for variant in (trial==2 ? ["new","v1"]:["v1","new"]) {
     let dir=base.appendingPathComponent(UUID().uuidString)
     try fm.createDirectory(at:dir,withIntermediateDirectories:false)
     times.copy=0; times.hash=0
     let r=usagebytes(0), w=usagebytes(1),start=now()
     var result=[URL]()
     if variant=="v1" {
       for u in urls { result.append(try Legacy.publish(u,beside:u,folder:dir,stem:u.lastPathComponent,extension:"bin")) }
     } else {
       let b=BatchCommit(root:dir.appendingPathComponent("ledger")){_ in}
       for u in urls { try b.stage(u,in:dir,stem:u.lastPathComponent,ext:"bin") }
       result=try b.publish()
     }
     let dt=now()-start
     let dr=usagebytes(0), dw=usagebytes(1)
     precondition(result.count==count)
     for u in result { precondition((try? u.resourceValues(forKeys:[.fileSizeKey]).fileSize)==size) }
     print("\(label),\(trial),\(variant),\(Double(dt)/1e6),\(Double(times.copy)/1e6),\(Double(times.hash)/1e6),\(r<0 ? -1 : dr-r),\(w<0 ? -1 : dw-w)")
     fflush(stdout)
     try fm.removeItem(at:dir)
   }
 }
 try fm.removeItem(at:src)
}
SWIFT
clang -c io.c -o io.o
swiftc -O *.swift io.o -o measure
./measure
