#include <gumbo.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

__AFL_FUZZ_INIT();

int main(void) {
	__AFL_INIT();
	char *src = 0;
	unsigned char *buf = __AFL_FUZZ_TESTCASE_BUF;
	while (__AFL_LOOP(10000)) {
		int len = __AFL_FUZZ_TESTCASE_LEN;
		char *tmp = realloc(src, len > 0 ? len : 1);
		if (!tmp) abort();
		src = tmp;
		/* size-fit copy so ASan sees over-reads past len */
		memcpy(src, buf, len);
		GumboOutput *output = gumbo_parse_with_options(
		    &kGumboDefaultOptions, src, len);
		gumbo_destroy_output(&kGumboDefaultOptions, output);
	}
	free(src);
	return 0;
}
