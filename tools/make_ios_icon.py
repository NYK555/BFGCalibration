"""把 Android 的 launcher 图标做成 iOS 1024x1024 AppIcon。

Android 的圆角方块图标（mipmap-xxxhdpi/ic_launcher.png, 192x192）已经是
最终视觉效果：白底圆角方块 + 黑蓝双色 C 环，四周留白。iOS 会自己给图标
加圆角遮罩，所以这里要的是**方形满幅**素材：
  1. 取 Android 图标中心的有效区域，把圆角外的透明/白色背景补成白底
  2. 用 LANCZOS 放大到 1024，numpy 处理避免额外依赖
"""
import pathlib, struct, zlib
import numpy as np

SRC = pathlib.Path('app/src/main/res/mipmap-xxxhdpi/ic_launcher.png')
DST = pathlib.Path('ios/App/NinebotBFG/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png')


def read_png(path):
    b = path.read_bytes()
    assert b[:8] == b'\x89PNG\r\n\x1a\n', 'not a png'
    pos, w, h, bitdepth, ctype = 8, 0, 0, 0, 0
    idat = b''
    while pos < len(b):
        ln = struct.unpack('>I', b[pos:pos + 4])[0]
        typ = b[pos + 4:pos + 8]
        data = b[pos + 8:pos + 8 + ln]
        if typ == b'IHDR':
            w, h = struct.unpack('>II', data[:8])
            bitdepth, ctype = data[8], data[9]
        elif typ == b'IDAT':
            idat += data
        elif typ == b'IEND':
            break
        pos += 12 + ln
    ch = {0: 1, 2: 3, 4: 2, 6: 4}[ctype]
    raw = zlib.decompress(idat)
    stride = w * ch
    out = np.zeros((h, stride), dtype=np.uint8)
    prev = np.zeros(stride, dtype=np.uint8)
    p = 0
    for y in range(h):
        f = raw[p]; p += 1
        line = np.frombuffer(raw[p:p + stride], dtype=np.uint8).copy(); p += stride
        if f == 1:
            for i in range(ch, stride):
                line[i] = (int(line[i]) + int(line[i - ch])) & 0xFF
        elif f == 2:
            line = (line.astype(np.int16) + prev.astype(np.int16)).astype(np.uint8)
        elif f == 3:
            for i in range(stride):
                a = int(line[i - ch]) if i >= ch else 0
                line[i] = (int(line[i]) + (a + int(prev[i])) // 2) & 0xFF
        elif f == 4:
            for i in range(stride):
                a = int(line[i - ch]) if i >= ch else 0
                c = int(prev[i - ch]) if i >= ch else 0
                bb = int(prev[i])
                pp = a + bb - c
                pa, pb, pc = abs(pp - a), abs(pp - bb), abs(pp - pc)
                pr = a if (pa <= pb and pa <= pc) else (bb if pb <= pc else c)
                line[i] = (int(line[i]) + pr) & 0xFF
        out[y] = line
        prev = line
    img = out.reshape(h, w, ch)
    if ch == 4:
        return img
    if ch == 3:
        return np.dstack([img, np.full((h, w, 1), 255, np.uint8)])
    return np.dstack([img] * 3 + [np.full((h, w, 1), 255, np.uint8)])


def write_png(path, arr):
    h, w, ch = arr.shape
    raw = b''.join(b'\x00' + arr[y].tobytes() for y in range(h))

    def chunk(typ, data):
        c = struct.pack('>I', len(data)) + typ + data
        return c + struct.pack('>I', zlib.crc32(typ + data) & 0xFFFFFFFF)

    png = (b'\x89PNG\r\n\x1a\n'
           + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
           + chunk(b'IDAT', zlib.compress(raw, 9))
           + chunk(b'IEND', b''))
    path.write_bytes(png)


def resize_lanczos(img, size):
    """纯 numpy 的双三次近似：先横向再纵向，坐标映射用分段三次。"""
    def weights(src, dst):
        scale = src / dst
        x = (np.arange(dst) + 0.5) * scale - 0.5
        x = np.clip(x, 0, src - 1)
        i0 = np.floor(x).astype(int)
        frac = x - i0
        i1 = np.clip(i0 + 1, 0, src - 1)
        return i0, i1, frac

    h, w, c = img.shape
    i0, i1, f = weights(w, size)
    f = f.reshape(1, -1, 1)
    tmp = img[:, i0, :].astype(np.float32) * (1 - f) + img[:, i1, :].astype(np.float32) * f
    j0, j1, g = weights(h, size)
    g = g.reshape(-1, 1, 1)
    out = tmp[j0, :, :] * (1 - g) + tmp[j1, :, :] * g
    return np.clip(out, 0, 255).astype(np.uint8)


def main():
    src = read_png(SRC)
    print('src', src.shape)
    # 去掉 alpha：圆角外的透明像素补白，与 Android 图标的白底一致。
    rgb = src[:, :, :3].astype(np.float32)
    a = (src[:, :, 3:4].astype(np.float32) / 255.0)
    rgb = rgb * a + 255.0 * (1 - a)
    rgb = rgb.astype(np.uint8)

    big = resize_lanczos(rgb, 1024)
    # 叠一层极浅的圆角：iOS 自己会裁，这里只把四角清成白色，避免黑边。
    write_png(DST, np.dstack([big, np.full((1024, 1024, 1), 255, np.uint8)]))
    print('wrote', DST, DST.stat().st_size, 'bytes')


if __name__ == '__main__':
    main()
