"""Convert the original project's cloud-only float buffer into an HDR strip.
This contains no land. Encoding with a known inverse saves texture bandwidth.
Rebuild the intermediate with clouds.cpp if the prior project's buffer is lost.
"""
import sys
from pathlib import Path
import cv2,numpy as np
root=Path(__file__).resolve().parents[2]
w,h=7680,2400
buf=np.memmap(sys.argv[1],mode='r',dtype='<f',shape=(h,w,3))
# Reserve 1.5x in the sRGB domain. Material undoes this before the AgX pass.
pixels=np.uint8(np.clip(buf[:1440,:,::-1]*(1/1.5)+.5,0,255))
cv2.imwrite(str(root/'landscape/alpine/cumulus.jpg'),pixels,[cv2.IMWRITE_JPEG_QUALITY,97])
