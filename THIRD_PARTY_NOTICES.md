# Third-Party Notices & Attributions

Aekou is distributed under the **GNU General Public License v3.0 (GPL-3.0)** (see [LICENSE](LICENSE)).

The local inference engine (`core/`) incorporates or builds upon open-source components and pretrained model architectures from the following projects. Their original copyright notices and license terms remain in full effect for their respective files:

| Component | Path / Scope | Upstream Project | Original License |
| --- | --- | --- | --- |
| **Seed-VC** | `core/inference.py`, `core/modules/{diffusion_transformer,flow_matching,length_regulator,commons,wavenet,audio}.py`, `core/configs/` | [Plachtaa/seed-vc](https://github.com/Plachtaa/seed-vc) | GPL-3.0 |
| **BigVGAN** | `core/modules/bigvgan/` | [NVIDIA/BigVGAN](https://github.com/NVIDIA/BigVGAN) (with adaptations from [jik876/hifi-gan](https://github.com/jik876/hifi-gan), [junjun3518/alias-free-torch](https://github.com/junjun3518/alias-free-torch), and [NVIDIA/apex](https://github.com/NVIDIA/apex)) | MIT & Apache-2.0 |
| **3D-Speaker (CAM++)** | `core/modules/campplus/` | [modelscope/3D-Speaker](https://github.com/modelscope/3D-Speaker) (Alibaba DAMO Academy) | Apache-2.0 |
| **CosyVoice HiFi-GAN** | `core/modules/hifigan/` | [FunAudioLLM/CosyVoice](https://github.com/FunAudioLLM/CosyVoice) (Alibaba Inc.) | Apache-2.0 |
| **OpenVoice** | `core/modules/openvoice/` | [myshell-ai/OpenVoice](https://github.com/myshell-ai/OpenVoice) | MIT |
| **EnCodec** | `core/modules/encodec.py` | [facebookresearch/encodec](https://github.com/facebookresearch/encodec) | MIT |
| **RMVPE** | `core/modules/rmvpe.py` | Vocal pitch estimation architecture used in RVC / Seed-VC | MIT |
| **python-audio-separator & UVR5** | Runtime dependency & separation models (BS-RoFormer, MDX-Net, VR DeNoise / De-Echo) | [nomadkaraoke/python-audio-separator](https://github.com/nomadkaraoke/python-audio-separator) & [Anjok07/ultimatevocalremovergui](https://github.com/Anjok07/ultimatevocalremovergui) | MIT |
| **Whisper** | Runtime speech feature extractor (`openai/whisper-small`) | [openai/whisper](https://github.com/openai/whisper) & [huggingface/transformers](https://github.com/huggingface/transformers) | MIT & Apache-2.0 |
| **python-build-standalone** | Portable CPython runtime distributed in release packages | [astral-sh/python-build-standalone](https://github.com/astral-sh/python-build-standalone) | CPython PSF-2.0 / BSD-3-Clause |

## Pretrained Weights & Responsible Use

Pretrained model weights downloaded at first launch (or imported via offline packages) are subject to the licenses and acceptable-use policies of their respective authors. Please only clone or convert voices for which you hold proper consent or rights, and comply with applicable laws regarding synthetic media and copyright.
