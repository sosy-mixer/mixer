"""Report public source locations and fixed compiler diagnostic categories only."""
import re
import sys

# Do not forward log contents, command lines, arguments, paths or environment values.
public = set("App Assist AudioPulse Engine FrameScan Planner Pulse Report Shared Studio StyleTiming Trends".split())
patterns = [
    ("ambig","ambiguous"), ("type-check","complex"), ("cannot infer","infer"),
    ("has no member","member"), ("cannot find","unknown"), ("no exact matches","overload"),
    ("does not conform","conformance"), ("isolation","isolation"), ("isolated","actor"),
    ("risks causing","transfer"), ("cannot convert","type"), ("generic parameter","generic"),
    ("is unavailable","unavailable"), ("missing argument","argument"), ("extraneous","label"),
    ("incorrect argument","label"), ("cannot assign","assignment"), ("cannot call","call"),
    ("escaping closure","escaping"), ("non-escaping","escape"), ("cannot use","usage"),
    ("must be unwrapped","optional"), ("optional chaining","optional"), ("must be called","call"),
    ("requires","requirement"), ("is inaccessible","private"), ("overlapping accesses","overlap"),
    ("throws","throws"), ("is not marked","try"), ("cannot be applied","operator"),
    ("has been renamed","renamed"), ("conflicting","conflict"), ("invalid","invalid"),
    ("expects","expected"), ("ambiguous use","ambiguous"), ("is ambiguous","ambiguous")
]
def diagnostic(stream):
    issues=[]
    for line in stream:
        hit=re.search(r'(?:^|/)([A-Za-z]+)\.swift:([0-9]{1,6}):([0-9]{1,5}): (?:fatal )?error: (.*)',line)
        if not hit or hit[1] not in public:
            continue
        kind=next((tag for phrase,tag in patterns if phrase in hit[4].lower()),"error")
        code=f"{hit[1]}-{int(hit[2])}-{int(hit[3])}-{kind}"
        if code not in issues:
            issues.append(code)
    return " ".join(issues[:4]) or "toolchain"
if __name__=="__main__":
    print(diagnostic(sys.stdin))
