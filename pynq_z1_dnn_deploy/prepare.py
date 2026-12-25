"""Run on Linux after generating the hls4ml project. No retraining."""
from pathlib import Path
import shutil, re, json
import numpy as np
root=Path(__file__).resolve().parent
project=root.parent
source=project/'outputs/hls4ml_dnn_basic/dnn_16_6_reuse4'
fw=source/'firmware'
assert fw.exists(), 'Run the hls4ml notebook conversion first'
defines=(fw/'defines.h').read_text()
for typ in ['input_t','result_t']:
    assert re.search(r'typedef\s+ap_fixed<\s*16\s*,\s*6\s*>\s+'+typ+r'\s*;',defines), f'{typ} must be ap_fixed<16,6>; adapt transport if precision changes'
assert 'input_1[21]' in (fw/'fastml_dnn.h').read_text()
assert not (root/'hls/generated').exists(), 'Generated snapshot exists; use a fresh workflow copy to avoid stale model/reference files'
shutil.copytree(fw,root/'hls/generated/firmware')
(root/'vectors').mkdir(exist_ok=True)
with np.load(project/'outputs/offline_algorithms_basic/test_vectors.npz') as data:
    x=np.asarray(data['X_scaled'][:1024],dtype=np.float64)
    assert x.shape[1]==21 and np.isfinite(x).all()
    # AP_TRN rounds toward negative infinity; AP_WRAP wraps overflow.
    # Enforce representable input range instead of silently wrapping features.
    assert ((x>=-32)&(x<32)).all(), 'Input range exceeds fixed-point representation'
    bits=(np.floor(x*1024).astype(np.int64)&65535).astype(np.uint32)
    np.savez(root/'vectors/inputs.npz', X_bits=bits, X_scaled=x.astype(np.float32),
             y=data['y'][:len(x)], flavour=data['flavour'][:len(x)], float_scores=data['DNN'][:len(x)])
np.savetxt(root/'vectors/inputs.txt',bits.reshape(-1),fmt='%u')
print('Prepared',len(bits),'jets and a frozen firmware snapshot')
