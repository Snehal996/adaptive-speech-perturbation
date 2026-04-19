
#include <Arduino.h>

const int SAMPLE_RATE = 16000;
const int FRAME_SIZE = 320;                 // 20 ms @ 16 kHz
const int BYTES_PER_FRAME = FRAME_SIZE * 4; // float32

// Buffers
static float frameBuf[FRAME_SIZE];
static float perturbed[FRAME_SIZE];
static float recovered[FRAME_SIZE];
static float noiseArr[FRAME_SIZE]; // store noise per frame

// Deterministic PRNG xorshift32
static uint32_t prng_state = 123456789u;
static inline uint32_t xorshift32() {
  uint32_t x = prng_state;
  x ^= x << 13;
  x ^= x >> 17;
  x ^= x << 5;
  prng_state = x;
  return x;
}
static inline float prng_uniform() {
  return (xorshift32() + 1.0f) / 4294967296.0f;
}
// Box-Muller for Gaussian
static inline float randn_boxmuller() {
  float u1 = prng_uniform();
  float u2 = prng_uniform();
  return sqrtf(-2.0f * logf(u1 + 1e-12f)) * cosf(2.0f * 3.14159265358979323846f * u2);
}

void setup() {
  Serial.begin(921600);
  Serial.setTimeout(3000); // readBytes timeout in ms
  while (!Serial) delay(10);
  // One-time ready message (remove if interfering)
  Serial.println("ESP32 ready");
  // Keep PRNG deterministic; prng_state already seeded
}

void loop() {
  // Read exactly BYTES_PER_FRAME bytes (blocks up to timeout)
  static uint8_t inBytes[BYTES_PER_FRAME];
  size_t got = Serial.readBytes((char*)inBytes, BYTES_PER_FRAME);
  if (got != BYTES_PER_FRAME) {
    // no full frame available yet
    delay(1);
    return;
  }

  // Interpret incoming bytes as float32 little-endian
  memcpy(frameBuf, inBytes, BYTES_PER_FRAME);

  // Compute frame energy and adaptive alpha
  double energy = 0.0;
  for (int i = 0; i < FRAME_SIZE; ++i) energy += (double)frameBuf[i] * frameBuf[i];
  float alpha = 0.01f + 0.15f * (float)(energy / (energy + 1e-10));

  // Generate noise once and perturb
  for (int i = 0; i < FRAME_SIZE; ++i) {
    noiseArr[i] = randn_boxmuller();
    perturbed[i] = frameBuf[i] + alpha * noiseArr[i];
  }

  // Recover using the same stored noise
  for (int i = 0; i < FRAME_SIZE; ++i) {
    recovered[i] = perturbed[i] - alpha * noiseArr[i];
  }

  // Send perturbed then recovered frames as raw float32 bytes
  Serial.write((uint8_t*)perturbed, BYTES_PER_FRAME);
  Serial.write((uint8_t*)recovered, BYTES_PER_FRAME);
  Serial.flush();

  // Small pause to avoid overwhelming USB buffer
  delay(1);
}
