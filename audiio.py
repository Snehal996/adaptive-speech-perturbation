# python_minimal_optionA.py
# Requires: pip install sounddevice pyserial numpy
import sounddevice as sd
import numpy as np
import serial, time, wave, sys, os

# Configuration
FS = 16000
FRAME_SIZE = 320
BYTES = FRAME_SIZE * 4
PORT = 'COM7'        # <-- set your ESP32 COM port or /dev/ttyUSB0
BAUD = 921600
TIMEOUT = 3.0        # seconds for read timeout
DURATION = 3         # seconds to record

def read_n_bytes(ser, n, timeout=TIMEOUT):
    buf = bytearray()
    start = time.time()
    while len(buf) < n and (time.time() - start) < timeout:
        chunk = ser.read(n - len(buf))
        if chunk:
            buf.extend(chunk)
    return bytes(buf)

def save_wav(filename, signal, fs=FS):
    signal = signal / (np.max(np.abs(signal)) + 1e-10)
    sig_int16 = (signal * 32767).astype(np.int16)
    with wave.open(filename, 'wb') as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(fs)
        wf.writeframes(sig_int16.tobytes())

def compute_metrics(orig, other):
    min_len = min(len(orig), len(other))
    o = orig[:min_len]
    r = other[:min_len]
    mse = np.mean((o - r)**2)
    snr = 10 * np.log10(np.sum(o**2) / (np.sum((o - r)**2) + 1e-10))
    return mse, snr

# Open serial
try:
    ser = serial.Serial(PORT, BAUD, timeout=0.01)
except Exception as e:
    print("Failed to open serial port:", e)
    sys.exit(1)

time.sleep(0.2)
ser.reset_input_buffer()
ser.reset_output_buffer()

# Record audio
print("Recording for {} seconds...".format(DURATION))
x = sd.rec(int(DURATION * FS), samplerate=FS, channels=1, dtype='float32')
sd.wait()
x = x.flatten()
print("Recording done.")

# Frame segmentation
numFrames = len(x) // FRAME_SIZE
x = x[:numFrames * FRAME_SIZE]
frames = np.reshape(x, (numFrames, FRAME_SIZE))

scrambled_all = []
recovered_all = []

print("Streaming frames to ESP32...")
for idx, f in enumerate(frames):
    ser.write(f.astype(np.float32).tobytes())
    ser.flush()
    # small delay to let ESP32 process
    time.sleep(0.005)

    sb = read_n_bytes(ser, BYTES, timeout=TIMEOUT)
    if len(sb) != BYTES:
        print(f"Incomplete scrambled frame {idx}: got {len(sb)} bytes")
        break
    scrambled = np.frombuffer(sb, dtype=np.float32)

    rb = read_n_bytes(ser, BYTES, timeout=TIMEOUT)
    if len(rb) != BYTES:
        print(f"Incomplete recovered frame {idx}: got {len(rb)} bytes")
        break
    recovered = np.frombuffer(rb, dtype=np.float32)

    scrambled_all.append(scrambled)
    recovered_all.append(recovered)
    if idx % 10 == 0:
        print("Frame", idx, "ok")

ser.close()

if len(scrambled_all) == 0:
    print("No frames received. Exiting.")
    sys.exit(1)

scrambledSignal = np.concatenate(scrambled_all)
recoveredSignal = np.concatenate(recovered_all)

# Save files
save_wav("eavesdropper.wav", scrambledSignal)
save_wav("reciever.wav", recoveredSignal)
save_wav("original.wav", x)
print("Saved scrambled.wav recovered.wav original.wav")

# Compute metrics
mse_scr, snr_scr = compute_metrics(x, scrambledSignal)
mse_rec, snr_rec = compute_metrics(x, recoveredSignal)
print(f"MSE Scrambled: {mse_scr:.6f}  SNR Scrambled: {snr_scr:.2f} dB")
print(f"MSE Recovered: {mse_rec:.6f}  SNR Recovered: {snr_rec:.2f} dB")

# Playback
print("Playing original...")
sd.play(x, FS); sd.wait()
print("Playing scrambled...")
sd.play(scrambledSignal, FS); sd.wait()
print("Playing recovered...")
sd.play(recoveredSignal, FS); sd.wait()
print("Done.")
