''
'' crt/win32/locale.bi -- locale category values of the Windows C runtime
''
'' msvcrt and UCRT number the categories differently from glibc: LC_ALL is 0
'' and the others follow in alphabetical order.  There is no LC_MESSAGES and
'' none of the other glibc-only categories.
''
#ifndef __crt_win32_locale_bi__
#define __crt_win32_locale_bi__

#define LC_ALL      0
#define LC_COLLATE  1
#define LC_CTYPE    2
#define LC_MONETARY 3
#define LC_NUMERIC  4
#define LC_TIME     5

#define LC_MIN      LC_ALL
#define LC_MAX      LC_TIME

#endif
