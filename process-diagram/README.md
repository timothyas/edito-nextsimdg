# EDITO process diagram

![](workflow.png)

```sh
pdflatex -interaction=nonstopmode -halt-on-error workflow.tex
cp build/workflow.pdf workflow.pdf
pdftoppm -png -singlefile -r 160 workflow.pdf workflow
```
