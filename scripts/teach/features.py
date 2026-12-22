"""Step 4. Runs the published model up to its last layer and keeps what that layer sees.

    features.py <published rec inference.onnx> <crops, without extension> <out>
"""
import onnx,onnxruntime as ort,numpy as np,json,sys
from onnx import helper
src,name,out=sys.argv[1:4]; m=onnx.load(src); g=m.graph; P={o:n for n in g.node for o in n.output}
def back(x):
    n=P[x]; return back(n.input[0]) if n.op_type=='Identity' else n
sm=back(g.output[0].name); add=back(sm.input[0]); I={t.name:t for t in g.initializer}
mm=next(back(i) for i in add.input if i in P and back(i).op_type=='MatMul')
def const(x):
    while x not in I: x=P[x].input[0]
    return onnx.numpy_helper.to_array(I[x])
W=const(mm.input[1]); b=next(const(i) for i in add.input if i not in P or back(i).op_type!='MatMul' if True and (i in I or P[i].op_type=='Identity') and i!=mm.output[0]).reshape(-1)
np.savez(f'{out}-head.npz',W=W,b=b); print('head',W.shape,b.shape)
del g.output[:]; g.output.append(helper.make_tensor_value_info(mm.input[0],1,None)); onnx.save(m,f'{out}-feat.onnx')
o=ort.SessionOptions(); o.intra_op_num_threads=4; s=ort.InferenceSession(f'{out}-feat.onnx',o); idx=json.load(open(name+'.json')); d=np.memmap(name+'.bin',np.uint8,'r')
F=[]; T=[]
for k,t,off,w in idx:
    x=d[off:off+3*48*w].reshape(1,3,48,w).astype(np.float32)/127.5-1
    f=s.run(None,{s.get_inputs()[0].name:x})[0][0]; F.append(f.astype(np.float16)); T.append(len(f))
np.save(f'{out}-F.npy',np.concatenate(F)); np.save(f'{out}-T.npy',np.array(T)); print(len(T),sum(T))
