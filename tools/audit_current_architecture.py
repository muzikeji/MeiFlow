#!/usr/bin/env python3
"""Source/build inventory only; counts do not claim runtime reachability or test coverage."""
from pathlib import Path
import collections
import json
import os
import re

ROOT=Path(__file__).resolve().parents[1]
EXCLUDE={'.git','.theos','packages','device-access','outputs','tests','docs','__pycache__','.claude'}
SOURCES={'.m','.mm','.c','.xm'}

def files():
    result=[]
    for directory,dirs,names in os.walk(ROOT):
        dirs[:]=[x for x in dirs if x not in EXCLUDE]
        result.extend(Path(directory)/name for name in names)
    return result

def target(makefile,target_name):
    text=makefile.read_text().replace('\\\n',' ')
    variables={}
    for name,op,value in re.findall(r'^([\w-]+)\s*(\+?=|:=|\?=)\s*(.*?)$',text,re.M):
        variables[name]=(variables.get(name,'')+' '+value) if op=='+=' else value
    value=variables.get(target_name,'')
    for _ in range(20):
        expanded=re.sub(r'\$\(([^)]+)\)',lambda m:variables.get(m[1],''),value)
        if expanded==value:break
        value=expanded
    return {(makefile.parent/name).resolve() for name in value.split() if Path(name).suffix in SOURCES}

def audit():
    paths=files(); by_name=collections.defaultdict(list)
    for path in paths:by_name[path.name].append(path)
    includes=[ROOT,ROOT/'prefs',*(ROOT/'SmallWindow').iterdir()]
    targets={name:target(ROOT/path,variable) for name,path,variable in (
        ('MeiFlow','Makefile','MeiFlow_FILES'),('MeiFlowCamera','Makefile','MeiFlowCamera_FILES'),
        ('MeiFlowPrefs','prefs/Makefile','MeiFlowPrefs_FILES'),('Diagnostics','Diagnostics/Makefile','meiflow-diagnostics_FILES'))}
    roots=set().union(*targets.values());closure=set();unresolved=[];queue=list(roots)
    while queue:
        p=queue.pop()
        if p in closure:continue
        if not p.is_file():raise RuntimeError(f'Missing production input: {p}')
        closure.add(p)
        for inc in re.findall(r'^\s*#\s*(?:include|import)\s*"([^"]+)"',p.read_text(errors='replace'),re.M):
            candidates=[p.parent/inc,*(base/inc for base in includes)]
            found=next((x.resolve() for x in candidates if x.is_file()),None)
            if not found and len(by_name[Path(inc).name])==1:found=by_name[Path(inc).name][0]
            if found and ROOT in found.parents:queue.append(found)
            elif not found:unresolved.append({'source':str(p.relative_to(ROOT)),'include':inc})
    service=ROOT/'SmallWindow/Service/MFSmallWindowService.m'
    slices=[service,*[service.parent/name for name in re.findall(r'^#include "([^"]+\.inc)"',service.read_text(),re.M)]]
    product_dirs={'SmallWindow','QuickReply','Barrage','Runtime','Notification','prefs','Diagnostics'}
    orphan=[p for p in paths if p.suffix in SOURCES and p.relative_to(ROOT).parts[0] in product_dirs and p not in closure]
    main_units=sorted(targets['MeiFlow'])
    main_inc=sorted(p for p in paths if p.suffix=='.inc' and p.relative_to(ROOT).parts[0] in {'SmallWindow','QuickReply','Runtime'})
    log_texts=[p.read_text(errors='replace') for p in [*main_units,*main_inc]]
    log_count=lambda pattern:sum(len(re.findall(pattern,text)) for text in log_texts)
    return {'targets':{k:len(v) for k,v in targets.items()},'uniqueCompileUnits':len(roots),
        'mainDylibCompileUnitLines':sum(len(p.read_text(errors='replace').splitlines()) for p in main_units),
        'mainDylibIncFiles':len(main_inc),
        'mainDylibAlwaysOnNSLog':log_count(r'\bNSLog\('),'mainDylibVerboseLog':log_count(r'\bMFVerboseLog\('),
        'quotedIncludeClosureFiles':len(closure),'quotedIncludeClosureLines':sum(len(p.read_text(errors='replace').splitlines()) for p in closure),
        'unresolvedQuotedIncludes':unresolved,'serviceIncludes':len(slices)-1,
        'serviceAggregateLines':sum(len(p.read_text().splitlines()) for p in slices),
        'serviceContextAssignmentsSelfOrWorker':sum(len(re.findall(r'\b(?:self|worker)\.context\.\w+\s*=(?!=)',p.read_text())) for p in slices),
        'nonProductionSourceCount':len(orphan),'nonProductionSourceLines':sum(len(p.read_text(errors='replace').splitlines()) for p in orphan),
        'nonProductionSources':sorted(str(p.relative_to(ROOT)) for p in orphan),
        'productionCompileUnits':sorted(str(p.relative_to(ROOT)) for p in roots),
        'limitations':['Quoted-include static closure, not runtime call reachability.','Non-production sources may be test fixtures or historical adapters; not automatically removable.']}

if __name__=='__main__':print(json.dumps(audit(),ensure_ascii=False,indent=2))
