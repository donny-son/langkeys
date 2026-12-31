# CohereASR

The Cohere Transcribe pipeline of [FluidAudio 0.18.6](https://github.com/FluidInference/FluidAudio/tree/v0.18.6),
copyright FluidInference, Apache License 2.0 (see `LICENSE`).

- `CoherePipeline.swift` and `Float16Conversion.swift` are unchanged.
- `CohereAsrConfig.swift` is changed: `Model.repo` is removed, because LangKeys downloads the
  model itself, and `Model` is marked as needing macOS 14, because LangKeys itself runs on 13.
- `Support.swift` is ours. It replaces FluidAudio's logger and model names.

Only these files are here because the whole package needs macOS 14 and brings text-to-speech, diarization and a
prebuilt library that LangKeys does not use.
