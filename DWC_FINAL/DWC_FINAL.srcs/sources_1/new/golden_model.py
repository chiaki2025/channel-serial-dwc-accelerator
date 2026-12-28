import numpy as np

DF = 112
DK = 3
M  = 32
PAD = 1
SHIFT_SCALE = 8

np.random.seed(42)

F_in   = np.random.randint(-64, 64, size=(M, DF, DF), dtype=np.int32)
K_hat  = np.random.randint(-32, 32, size=(M, DK, DK), dtype=np.int32)
Bias   = np.random.randint(-500, 501, size=(M,), dtype=np.int32)
G_out  = np.zeros((M, DF, DF), dtype=np.int32)

print("Dang tinh toan Golden Model...")
for c in range(M):
    F_pad = np.pad(F_in[c], pad_width=PAD, mode='constant', constant_values=0)
    for k in range(DF):
        for l in range(DF):
            window = F_pad[k:k+DK, l:l+DK]
            acc = int(Bias[c]) + int(np.sum(window * K_hat[c]))
            val_quant = acc >> SHIFT_SCALE
            if val_quant < 0:
                G_out[c, k, l] = 0
            elif val_quant > 127:
                G_out[c, k, l] = 127
            else:
                G_out[c, k, l] = val_quant

def to_hex8(val):
    return f"{int(val) & 0xFF:02x}"

with open("input_stream.hex", "w") as f_in:
    for c in range(M):
        for w in K_hat[c].flatten():
            f_in.write(to_hex8(w) + "\n")
        b_val = int(Bias[c])
        for byte_idx in range(4):
            f_in.write(to_hex8((b_val >> (8 * byte_idx)) & 0xFF) + "\n")
        for px in F_in[c].flatten():
            f_in.write(to_hex8(px) + "\n")

with open("golden_output.hex", "w") as f_out:
    for val in G_out.flatten():
        f_out.write(to_hex8(val) + "\n")

print("Hoan tat! Da xuat input_stream.hex va golden_output.hex.")
