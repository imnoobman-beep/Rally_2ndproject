# Run from a scratch directory containing pose.pt (YOLO11n-pose, Ultralytics 8.4.235, ONNX 1.17). Copy pose_lite.onnx to android/app/src/main/assets.
import onnx, numpy as np, shutil
from ultralytics import YOLO
from onnx import numpy_helper, helper, TensorProto
shutil.copyfile('pose.pt','pose_lite.pt')
YOLO('pose_lite.pt').export(format='onnx',imgsz=480,opset=17,simplify=False,device='cpu')
m=onnx.load('pose_lite.onnx')
casts=[]
for t in m.graph.initializer:
 if t.data_type!=TensorProto.FLOAT or len(t.dims)!=4: continue
 name=t.name
 a=numpy_helper.to_array(t).astype(np.float16)
 assert np.isfinite(a).all()
 t.CopyFrom(numpy_helper.from_array(a,name+'_half'))
 casts.append(helper.make_node('Cast',[t.name],[name],to=TensorProto.FLOAT))
nodes=casts+list(m.graph.node)
del m.graph.node[:]
m.graph.node.extend(nodes)
onnx.checker.check_model(m)
onnx.save(m,'pose_lite.onnx')
print(len(casts),m.graph.output[0])
