"""One public CI status line. Only allowlisted source locations and fixed diagnostic labels.
Full diagnostics belong in the Expo job log, never in the repository or job name.
"""
import re
import sys
from pathlib import Path

def summary(lines, files):
    categories = (
        ("unable to type-check", "typecheck"),
        ("ambiguous", "ambiguous"),
        ("cannot find", "unresolved"),
        ("has no member", "member"),
        ("cannot convert", "conversion"),
        ("argument", "argument"),
        ("inaccessible", "visibility"),
        ("inferred", "inference"),
        ("could not be inferred", "inference"),
        ("actor-isolated", "isolation"),
        ("data races", "isolation"),
        ("unavailable", "availability"),
        ("requires", "constraint"),
        ("not marked with", "throws"),
        ("captur", "capture"),
        ("mutating", "mutability"),
        ("conflicting", "conflict"),
        ("operator", "operator"),
        ("conform", "conformance"),
        ("used before", "initialization"),
        ("linker command failed", "linker"),
    )
    locations=[]
    stage="Preparation"
    for line in lines:
        if line.startswith("Building the Live Activity"): stage="Widget"
        elif line.startswith("Building the editor"): stage="Editor"
        elif line.startswith("Checking the bundle"): stage="Packaging"
        elif "linker command failed" in line: stage="Linker"
        match=re.search(r"(?:^|/)([A-Za-z][A-Za-z0-9]{0,35})\.swift:(\d{1,6}):(\d{1,5}): error: (.*)",line)
        if not match or match[1] not in files: continue
        label=next((tag for term,tag in categories if term in match[4].lower()),"Swift")
        item=(match[1],match[2],match[3],label)
        if item not in locations: locations.append(item)
    if not locations: return stage+" failed"
    out="%d errors"%len(locations)
    for name,n,col,tag in locations:
        piece=" | "+name+":"+n+":"+col+" "+tag
        if len(out+piece)>96: break
        out+=piece
    return out

if __name__=="__main__":
    print(summary(sys.stdin,{p.stem for p in Path(".").glob("*.swift")}))
