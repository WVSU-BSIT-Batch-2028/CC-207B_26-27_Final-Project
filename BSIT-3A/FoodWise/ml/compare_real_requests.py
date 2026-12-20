"""Local evaluation; input JSON files must be consented and independently annotated.
No network requests. Never appends requests to training data automatically.
"""
import argparse, json, os, re, string, subprocess, tempfile
from pathlib import Path
os.environ['TF_CPP_MIN_LOG_LEVEL']='3'
import numpy as np
import tensorflow as tf

def main():
    p=argparse.ArgumentParser()
    p.add_argument('inputs',nargs='+',type=Path)
    p.add_argument('--dart',default='dart')
    p.add_argument('--output',type=Path,required=True)
    args=p.parse_args()
    root=Path(__file__).resolve().parents[1]; assets=root/'assets/ai'
    vocab=json.loads((assets/'vocabulary.json').read_text()); labels=json.loads((assets/'labels.json').read_text())
    cfg=json.loads((assets/'model_config.json').read_text()); lookup={w:i for i,w in enumerate(vocab['vocabulary'])}
    model=tf.lite.Interpreter(model_path=str(assets/'foodwise_intent.tflite')); model.allocate_tensors()
    inp,out=model.get_input_details()[0],model.get_output_details()[0]
    rows=[]; seen=set()
    for path in args.inputs:
        obj=json.loads(path.read_text(encoding='utf-8-sig'))
        for row in (obj if isinstance(obj,list) else [obj]):
            if row.get('consent') is not True or row.get('deidentifiedReviewed') is not True:
                raise ValueError('Consent and manual de-identification review required')
            if not isinstance(row.get('labels'),list) or set(row['labels'])-set(labels):
                raise ValueError('Independent labels are required (empty list allowed for unrelated input)')
            text=row.get('text','').strip()
            if not text or len(text)>500: raise ValueError('Request must contain 1–500 characters')
            if text.casefold() in seen: raise ValueError('Duplicate request; deduplicate before evaluation')
            seen.add(text.casefold())
            words=re.sub(r'\s+',' ',text.lower().translate(str.maketrans('','',string.punctuation))).strip().split()
            ids=[lookup.get(w,1) for w in words][:vocab['max_sequence_length']]
            coverage=sum(i>1 for i in ids)/len(ids) if ids else 0
            padded=ids+[0]*(vocab['max_sequence_length']-len(ids))
            model.set_tensor(inp['index'],np.array([padded],dtype=np.int32));model.invoke()
            values=model.get_tensor(out['index'])[0]
            if not np.isfinite(values).all(): raise ValueError('Non-finite model output')
            rows.append({'text':text,'expected':row['labels'],'coverage':coverage,'scores':values.tolist()})
    payload={'labels':labels,'threshold':cfg['confidence_threshold'],'modelVersion':cfg.get('model_version'),'rows':rows}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    # Use a unique file, not a restrictive temporary directory (Windows compatible).
    fd,name=tempfile.mkstemp(suffix='.json')
    try:
        with os.fdopen(fd,'w',encoding='utf-8') as f:json.dump(payload,f)
        subprocess.run([args.dart,'--disable-dart-dev','--packages=.dart_tool/package_config.json',
            'tool/compare_requests.dart',name,str(args.output.resolve())],cwd=root,check=True)
    finally:Path(name).unlink(missing_ok=True)

if __name__=='__main__':main()
