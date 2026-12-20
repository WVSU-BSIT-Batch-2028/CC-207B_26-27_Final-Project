"""Validation-selected retraining, preserving original held-out split.

Run: python ml/retrain_model.py
Generated examples are TRAINING ONLY and recorded in augmentation.csv.
The previously inspected test set is a regression set, not independent user data.
"""
import os
os.environ['TF_CPP_MIN_LOG_LEVEL'] = '3'
import tempfile
from pathlib import Path
_temp = Path(__file__).resolve().parent / 'runs' / 'tmp'
_temp.mkdir(parents=True, exist_ok=True)
tempfile.tempdir = str(_temp)
import csv
import hashlib
import json
import shutil
import numpy as np
import tensorflow as tf
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.multiclass import OneVsRestClassifier
from sklearn.linear_model import LogisticRegression
import training_common as base
from export_utils import configure_export_temp
configure_export_temp()

ROOT = Path(__file__).resolve().parent.parent
RUN = ROOT / 'ml' / 'runs' / 'v2'
RUN.mkdir(parents=True, exist_ok=True)
BASELINE = ROOT / 'ml' / 'baseline'
BASELINE.mkdir(exist_ok=True)
for name in ['foodwise_intent.tflite', 'vocabulary.json', 'labels.json', 'model_config.json']:
    dest = BASELINE / name
    if not dest.exists(): shutil.copy2(ROOT / 'assets' / 'ai' / name, dest)
for name in ['training_metrics.json', 'foodwise_intent.keras', 'split_indices.json']:
    dest = BASELINE / name
    if not dest.exists(): shutil.copy2(ROOT / 'ml' / name, dest)

texts, y = base.load_data()
split = json.loads((BASELINE / 'split_indices.json').read_text())
train, val, test = [np.array(split[k]) for k in ['train', 'validation', 'test']]
assert len(set(train) | set(val) | set(test)) == len(texts)
assert not (set(train) & set(val) or set(train) & set(test) or set(val) & set(test))
augment = []
seen = set(texts)
def add(text, labels):
    normalized = base.normalize(text)
    if normalized in seen: return
    seen.add(normalized)
    augment.append((normalized, labels))

# Explicit provenance: AI-authored controlled phrases, not real user feedback.
for kind, words in {
    'meal_breakfast': ['breakfast', 'almusal', 'morning meal'],
    'meal_lunch': ['lunch', 'tanghalian', 'midday meal'],
    'meal_dinner': ['dinner', 'hapunan', 'evening meal'],
    'meal_snack': ['snack', 'merienda', 'meryenda'],
}.items():
    for word in words:
        for template in ['I would like {}', 'Can you suggest {}', 'Help me choose {}', 'Gusto ko ng {}', 'Please find {} for me']:
            add(template.format(word), [kind])
for food, words in {
    'chicken': ['chicken', 'manok'], 'fish': ['fish', 'isda'],
    'egg': ['eggs', 'itlog'], 'rice': ['rice', 'kanin'],
    'vegetables': ['vegetables', 'gulay'], 'noodles': ['noodles', 'pancit'],
    'fruit': ['fruit', 'prutas'],
}.items():
    for word in words:
        for template in ['I would like {}', 'Please suggest food with {}', 'Gusto ko ng {}', 'I prefer {} today']:
            add(template.format(word), ['pref_' + food])
        for template in ['I do not want {}', 'Please exclude {}', 'Ayoko ng {}', 'Walang {} please']:
            add(template.format(word), ['avoid_egg'] if food == 'egg' else ['avoid_seafood'] if food == 'fish' else [])
for food, words in {
    'peanuts': ['peanuts', 'mani'], 'dairy': ['dairy', 'milk'],
    'seafood': ['seafood', 'shrimp'], 'egg': ['egg', 'eggs'],
    'gluten': ['gluten', 'wheat'],
}.items():
    for word in words:
        for template in ['I am allergic to {}', 'My allergy is {}', '{} causes an allergic reaction']:
            add(template.format(word), ['allergy_' + food])
        for template in ['I am not allergic to {}', 'I have no allergy to {}', 'No allergy to {}']:
            add(template.format(word), [])
        for template in ['Please avoid {}', 'Food without {}', 'No {} in my meal']:
            add(template.format(word), ['avoid_' + food])
for phrase in ['not spicy', 'hindi maanghang', 'no chili', 'without hot sauce']:
    for prefix in ['Please make it ', 'I want food that is ', '']:
        add(prefix + phrase, ['avoid_spicy'])
for text in ['hello there', 'thank you', 'goodbye', 'tell me a joke', 'what is the weather',
             'help me with algebra', 'play a song', 'what time is it', 'who are you',
             'I need directions', 'write an essay', 'show me a movie', 'book a flight',
             'open settings', 'change my password', 'how are you', 'what is my name']:
    add(text, [])
with (ROOT / 'ml' / 'augmentation.csv').open('w', newline='', encoding='utf-8') as f:
    writer = csv.writer(f); writer.writerow(['text', 'labels', 'source'])
    writer.writerows((t, '|'.join(ls), 'AI-authored training-only v2') for t, ls in augment)
train_text = [texts[i] for i in train] + [t for t, _ in augment]
train_y = np.concatenate([y[train], np.array([[float(l in ls) for l in base.LABELS] for _, ls in augment], dtype=np.float32)])
vectorizer = tf.keras.layers.TextVectorization(max_tokens=2000, output_mode='int', output_sequence_length=32, standardize=None)
vectorizer.adapt(np.array(train_text))
vocab = vectorizer.get_vocabulary()
xtrain = vectorizer(np.array(train_text)).numpy().astype('int32')
xval = vectorizer(np.array([texts[i] for i in val])).numpy().astype('int32')

def make_model():
    tf.keras.utils.set_random_seed(42)
    inp = tf.keras.Input(shape=(32,), dtype='int32')
    embedding = tf.keras.layers.Embedding(len(vocab), 48)(inp)
    # Convolutions preserve local word order, unlike average pooling alone.
    pools = [tf.keras.layers.GlobalMaxPooling1D()(tf.keras.layers.Conv1D(48, k, activation='relu')(embedding)) for k in (1, 2, 3)]
    x = tf.keras.layers.Concatenate()(pools)
    x = tf.keras.layers.Dropout(.2)(x)
    x = tf.keras.layers.Dense(64, activation='relu')(x)
    out = tf.keras.layers.Dense(len(base.LABELS), activation='sigmoid')(x)
    model = tf.keras.Model(inp, out)
    model.compile(optimizer=tf.keras.optimizers.Adam(.0015), loss=base.weighted_loss_for(train_y))
    return model

model = make_model()
history = model.fit(xtrain, train_y, validation_data=(xval, y[val]), epochs=120, batch_size=32, verbose=2,
    callbacks=[tf.keras.callbacks.EarlyStopping(monitor='val_loss', patience=15, restore_best_weights=True),
               tf.keras.callbacks.ReduceLROnPlateau(monitor='val_loss', patience=5, factor=.5)])
val_probs = model.predict(xval, verbose=0)
threshold = base.choose_threshold(y[val], val_probs)
candidate_val = base.score(y[val], val_probs, threshold)[2]

old_vocab = json.loads((BASELINE / 'vocabulary.json').read_text())['vocabulary']
old_lookup = {w:i for i,w in enumerate(old_vocab)}
def old_tokens(text):
    ids = [old_lookup.get(w, 1) for w in text.split()][:32]
    return ids + [0]*(32-len(ids))
old_model = tf.keras.models.load_model(BASELINE / 'foodwise_intent.keras', compile=False)
old_threshold = json.loads((BASELINE / 'model_config.json').read_text())['confidence_threshold']
baseline_val = base.score(y[val], old_model.predict(np.array([old_tokens(texts[i]) for i in val]), verbose=0), old_threshold)[2]

# A simple statistical baseline makes the architectural tradeoff reviewable.
tfidf = TfidfVectorizer(ngram_range=(1,2), sublinear_tf=True)
linear = OneVsRestClassifier(LogisticRegression(C=4, class_weight='balanced', max_iter=1000))
linear.fit(tfidf.fit_transform(train_text), train_y)
linear_val_probs = linear.predict_proba(tfidf.transform([texts[i] for i in val]))
linear_threshold = base.choose_threshold(y[val], linear_val_probs)
linear_val = base.score(y[val], linear_val_probs, linear_threshold)[2]

# Choose using validation only; evaluate regression test after this decision.
selected = candidate_val > baseline_val
model.save(RUN / 'candidate.keras')
base.save_json(RUN / 'history.json', history.history)
test_probs = model.predict(vectorizer(np.array([texts[i] for i in test])).numpy(), verbose=0)
candidate_metrics = base.evaluate(y[test], test_probs, threshold)
linear_metrics = base.evaluate(y[test], linear.predict_proba(tfidf.transform([texts[i] for i in test])), linear_threshold)
report = {
    'selection_criterion': 'validation micro F1; candidate must exceed original',
    'baseline_validation_micro_f1': baseline_val,
    'candidate_validation_micro_f1': candidate_val,
    'tfidf_validation_micro_f1': linear_val,
    'training_original': len(train), 'training_generated': len(augment),
    'validation': len(val), 'regression_test': len(test),
    'selected_candidate': selected,
    'candidate_test': candidate_metrics, 'tfidf_test': linear_metrics,
    'dataset_sha256': hashlib.sha256(base.DATA_FILE.read_bytes()).hexdigest(),
    'limitation': 'Synthetic dataset and previously inspected regression test. Independent target-user validation remains required.',
}
if selected:
    base.export_model(model, vocab, threshold)
    base.save_json(ROOT / 'ml' / 'training_metrics.json', candidate_metrics)
    config_path = ROOT / 'assets' / 'ai' / 'model_config.json'
    config = json.loads(config_path.read_text());config.update(model_version='v2-cnn', dataset_sha256=report['dataset_sha256'])
    base.save_json(config_path, config)
base.save_json(ROOT / 'ml' / 'retraining_report.json', report)
print('RETRAINING_RESULT', json.dumps({k:v for k,v in report.items() if k not in ['candidate_test','tfidf_test']}))
