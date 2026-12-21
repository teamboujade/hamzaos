.PHONY: lint iso test-qemu clean

lint:
	bash scripts/lint.sh

iso:
	bash scripts/build-docker.sh

test-qemu:
	bash scripts/test-qemu.sh "$$(ls -1t out/*.iso | head -n 1)" all 900

clean:
	rm -rf out build.log
