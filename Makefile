# make -> dino.crt (cartouche C64 de 8 Ko)
dino.crt: build/dino.bin outils/mkcrt.py
	python3 -I outils/mkcrt.py $< $@ "DINO"

build/dino.bin: build/dino.o cartouche.cfg
	ld65 -C cartouche.cfg -o $@ -m build/dino.map -Ln build/dino.lbl build/dino.o

build/dino.o: src/dino.s build/dessins.inc
	ca65 -g -o $@ src/dino.s

build/dessins.inc: outils/dessins.py $(wildcard art/*.png)
	@mkdir -p build
	python3 -I outils/dessins.py art $@

essais: dino.crt
	tests/lance.sh

clean:
	rm -rf build dino.crt
.PHONY: essais clean
