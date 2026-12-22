# NSFW model used for upload moderation

- Model: `Freepik/nsfw_image_detector` (https://huggingface.co/Freepik/nsfw_image_detector), MIT license.
  EVA-02 base (patch14, 448px) fine-tuned by Freepik into 4 levels: neutral, low, medium, high.
  Base model: `timm/eva02_base_patch14_448.mim_in22k_ft_in22k_in1k` (MIT).
- `nsfw-eva02-448-int8.onnx` is that model converted to ONNX (opset 17) and shrunk with dynamic int8 quantization of
  the MatMul/Gemm layers (ONNX Runtime). Output order: [neutral, low, medium, high] logits.
- Preprocessing: squash-resize the whole image to 448x448 (bicubic), RGB, mean/std = CLIP
  (0.48145466, 0.4578275, 0.40821073) / (0.26862954, 0.26130258, 0.27577711).
- MIT license text: Copyright (c) Freepik Company S.L. Permission is hereby granted, free of charge, to any person
  obtaining a copy of this software and associated documentation files, to deal in the Software without restriction,
  subject to including this copyright and permission notice in all copies or substantial portions of the Software.
  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND.
