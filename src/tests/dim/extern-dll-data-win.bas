' TEST_MODE : COMPILE_AND_RUN_OK

'' A variable declared EXTERN (without IMPORT) may live in a DLL, here msvcrt's
'' _environ and _sys_nerr.  gas64 on win64 addressed it as X[rip], which cannot
'' reach a DLL and crashed; it now reads its address from a .refptr.X pointer,
'' as gcc does.  EXTERN variables of this module (array, UDT, address-of and
'' indexing through a variable) must keep working through the same pointer.

#define assert_(e) if (e) = 0 then fb_Assert(__FILE__, __LINE__, __FUNCTION__, #e)

#if defined( __FB_WIN32__ )
	extern "C"
		extern dll_environ alias "_environ" as zstring ptr ptr
		extern dll_nerr alias "_sys_nerr" as long
	end extern

	assert_( dll_environ <> 0 )
	assert_( *dll_environ[0] <> "" )
	assert_( dll_nerr > 2 )
#endif

type Pt
	x as long
	y as long
end type

extern g_n as long
extern g_arr(0 to 9) as long
extern g_pt as Pt

sub useExterns( )
	dim i as integer = 7
	g_n += 1
	assert_( g_n = 6 )
	assert_( g_arr(i) = 70 )
	assert_( @g_arr(i) - @g_arr(0) = 7 )
	assert_( i = 7 )
	g_arr(i) = 77
	assert_( g_arr(7) = 77 )
	assert_( *(@g_pt.y) = 4 )
	assert_( @g_pt.y - @g_pt.x = 1 )
	g_pt.y *= 3
	assert_( g_pt.y = 12 )
end sub

dim shared g_n as long = 5
dim shared g_arr(0 to 9) as long
dim shared g_pt as Pt = ( 3, 4 )
dim shared p as long ptr = @g_n

for i as integer = 0 to 9
	g_arr(i) = i * 10
next
useExterns( )
assert_( *p = 6 )
