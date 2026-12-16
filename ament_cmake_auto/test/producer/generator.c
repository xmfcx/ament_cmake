#include <stdio.h>

int main(int argc, char ** argv)
{
  FILE * file;
  if (argc != 2 || !(file = fopen(argv[1], "w"))) {
    return 1;
  }
  fputs("int generated(void) {return 42;}\n", file);
  return fclose(file) != 0;
}
