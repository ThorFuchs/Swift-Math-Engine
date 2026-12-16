# Handwriting evaluation: image to LaTeX with large multimodal models

Experiment for a possible handwriting frontend (see the research report in the project).
Not part of the package; nothing here is built or shipped.

Corpus: the 100 test formulas of Google's MathWriting excerpt (CC BY-NC-SA 4.0, used for
evaluation only, never committed). `prepare.py` downloads it and renders each ink to `img/`.

    python3 prepare.py                      # corpus.json + img/
    python3 run.py fm pcc                   # macOS 27: Apple model on Private Cloud Compute
    python3 run.py fm on-device             # macOS 27: Apple on-device model
    python3 run.py anthropic <model>        # needs ANTHROPIC_API_KEY
    python3 run.py openai <model>           # needs OPENAI_API_KEY
    python3 run.py gemini <model>           # needs GEMINI_API_KEY
    python3 score.py                        # table over results/*.jsonl

Python standard library only. Every model gets the same prompt (`PROMPT` in run.py).
An interrupted run resumes where it stopped.
