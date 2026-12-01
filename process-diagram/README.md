# EDITO process diagram

![](workflow.png)

```sh
pdflatex -interaction=nonstopmode -halt-on-error workflow.tex
cp build/workflow.pdf workflow.pdf
pdftoppm -png -singlefile -r 160 workflow.pdf workflow
```

Create the `build` directory first if needed. No package downloads are required
in the installation used to create this draft.
