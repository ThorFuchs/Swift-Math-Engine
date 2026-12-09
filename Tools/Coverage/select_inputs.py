# Unique KaTeX-accepted (source, mode) pairs for the engine run; at most three
# accepted probes per surface and mode.
import json, collections
rs = json.load(open('reference.json'))
inputs, per_surface = {}, collections.defaultdict(int)
for c in rs:
    for mode, key in (('inline', 'katexInline'), ('display', 'katexDisplay')):
        if not c[key]: continue
        if c['group'] == 'surface':
            if per_surface[(c['key'], mode)] >= 3: continue
            per_surface[(c['key'], mode)] += 1
        inputs[(c['source'], mode)] = 1
json.dump([{'source': s, 'display': m == 'display'} for (s, m) in inputs], open('engine_inputs.json', 'w'))
print(len(inputs))
