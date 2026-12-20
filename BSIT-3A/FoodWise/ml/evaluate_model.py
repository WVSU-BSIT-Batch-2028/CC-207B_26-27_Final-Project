"""Evaluate exported TFLite. --dataset custom.csv evaluates every supplied row.

Default: the original 106-example regression split (not a new real-user test).
CSV columns text,labels; labels may be empty for out-of-domain requests.
"""
import argparse,csv,json,re,string,os
os.environ['TF_CPP_MIN_LOG_LEVEL']='3'
from pathlib import Path
import numpy as np
import tensorflow as tf
from sklearn.metrics import precision_recall_fscore_support

def main():
    p=Path(__file__).resolve().parent.parent
    parser=argparse.ArgumentParser()
    parser.add_argument('--dataset',type=Path)
    parser.add_argument('--output',type=Path,default=p/'ml'/'export_evaluation.json')
    args=parser.parse_args()
    a=p/'assets'/'ai'
    vocabulary=json.loads((a/'vocabulary.json').read_text())
    labels=json.loads((a/'labels.json').read_text())
    config=json.loads((a/'model_config.json').read_text())
    lookup={w:i for i,w in enumerate(vocabulary['vocabulary'])}
    length=vocabulary['max_sequence_length']
    rows=list(csv.DictReader((args.dataset or p/'ml'/'training_data_clean.csv').open(encoding='utf-8-sig')))
    if args.dataset is None:
        split=json.loads((p/'ml'/'split_indices.json').read_text())
        rows=[rows[i] for i in split['test']]
    if not rows: raise ValueError('Evaluation dataset is empty')
    model=tf.lite.Interpreter(model_path=str(a/'foodwise_intent.tflite'))
    model.allocate_tensors()
    inp,out=model.get_input_details()[0],model.get_output_details()[0]
    y=[]; predictions=[]
    for row in rows:
        targets={l.strip() for l in row['labels'].split('|') if l.strip()}
        if targets-set(labels): raise ValueError('Unknown expected label')
        text=re.sub(r'\s+',' ',row['text'].lower().translate(str.maketrans('','',string.punctuation))).strip()
        ids=[lookup.get(w,1) for w in text.split()][:length]
        model.set_tensor(inp['index'],np.array([ids+[0]*(length-len(ids))],dtype=np.int32))
        model.invoke()
        probs=model.get_tensor(out['index'])[0]
        if not np.isfinite(probs).all(): raise ValueError('Non-finite model output')
        y.append([int(l in targets) for l in labels]);predictions.append(probs>=config['confidence_threshold'])
    precision,recall,f1,_=precision_recall_fscore_support(y,predictions,average='micro',zero_division=0)
    pp,rr,ff,support=precision_recall_fscore_support(y,predictions,average=None,zero_division=0)
    report={'examples':len(rows),'micro_precision':precision,'micro_recall':recall,'micro_f1':f1,
      'macro_f1':float(np.mean(ff)),'exact_match':float(np.mean(np.all(np.array(y)==predictions,axis=1))),
      'dataset':str(args.dataset) if args.dataset else 'original synthetic regression split',
      'model_version':config.get('model_version','v1'),
      'per_label':{l:{'precision':float(pp[i]),'recall':float(rr[i]),'f1':float(ff[i]),'support':int(support[i])} for i,l in enumerate(labels)}}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(report,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k!='per_label'},indent=2))
if __name__=='__main__':main()
