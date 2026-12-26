'' reflection la compilare pe câmpurile unui TYPE: static for each f in
'' fieldsof( T ), fieldof( x, f ), atribute pe câmpuri și pe tipuri
''
'' Erorile sunt verificate în tests/errors/reflection-fields-errors.bas.

#include "fbcunit.bi"

#if __FB_ATTRIBUTES__ < 3
	#error "__FB_ATTRIBUTES__"
#endif

type Key attribute
	Name as string
	Lo as long = 0
end type

type Table attribute
	Name as string
end type

type Ignore attribute
end type

type Part
	as long p, q
	declare constructor( )
	declare constructor( byval a as long, byval b as long )
	declare function Sum( ) as long
end type
constructor Part( )
end constructor
constructor Part( byval a as long, byval b as long )
	p = a : q = b
end constructor
function Part.Sum( ) as long
	function = p + q
end function

type Colour
	as ubyte r, g, b
end type

enum Mode
	mOff
	mOn
end enum

[Table( "tot" )]
type Every
	enum Kind
		kOne
	end enum
	[Key( "a", 3 )] as long A, camelCase
	Text as string = "txt"
	U as ustring
	Z as zstring * 8
	W as wstring * 9
	F as string * 5
	Arr( 1 to 3 ) as short
	Matrix( 0 to 1, 0 to 2 ) as long
	Dyn( any ) as string
	b1 : 3 as ulong
	b2 : 5 as ulong
	union
		u1 as long
		u2 as single
		type
			t1 as short
			t2 as short
		end type
	end union
	[Ignore] as Part Inn
	as Every ptr pNext
	as function( byval as long ) as long fn
	as sub( byref as long ) sb
	as const long k = 11
	as Mode md
	as double d
	static as long st
	const CC = 5
	declare sub Meth( )
	declare property Pr( ) as long
end type
dim Every.st as long
sub Every.Meth( )
end sub
property Every.Pr( ) as long
	property = 1
end property

type Base0 extends object
	[Key( "id" )] as long Id = 7
	as string bName = "b"
	declare virtual function Kind( ) as string
end type
function Base0.Kind( ) as string
	function = "Base0"
end function

type Derived extends Base0
	as long Id = 8
	as long extra = 9
	declare function Kind( ) as string override
end type
function Derived.Kind( ) as string
	function = "Derived"
end function

type Derived2 extends Derived
	as long last = 10
end type

union Either
	as long a
	as single b
end union

type Hidden
	as long pub = 1
	declare function Names( ) as string
	declare function Total( ) as long
	declare static function Get( byref x as const Hidden ) as string
private:
	[Key( "secret" )] as long priv = 2
protected:
	as long prot = 3
end type
function Hidden.Names( ) as string
	dim as string s
	static for each f in fieldsof( Hidden )
		s += f.Name + str( f.Index ) + ";"
	next
	function = s
end function
function Hidden.Total( ) as long
	dim as long n
	static for each f in fieldsof( Hidden )
		n += fieldof( this, f )
	next
	function = n
end function
function Hidden.Get( byref x as const Hidden ) as string
	dim as string s
	static for each f in fieldsof( Hidden )
		s += str( fieldof( x, f ) )
	next
	function = s
end function

type HiddenPlain
	as long pub = 1
private:
	as long priv = 2
protected:
	as long prot = 3
end type

type HiddenChild extends HiddenPlain
	as long own
	declare function Names( ) as string
end type
function HiddenChild.Names( ) as string
	dim as string s
	static for each f in fieldsof( HiddenChild, base )
		s += f.Name + ";"
	next
	function = s
end function

'' atributele stau pe generic, deci le are fiecare instanță
[Table( "cutie" )]
type Box( of T )
	[Key( "val", 2 )] as T boxValue
	as Box( of T ) ptr pNext
	as T items( 0 to 1 )
end type

function FieldNames( of T )( ) as string
	dim as string s
	static for each f in fieldsof( T )
		s += f.Name + ";"
	next
	function = s
end function

function AllNames( of T )( ) as string
	dim as string s
	static for each f in fieldsof( T, base )
		s += f.Name + ";"
	next
	function = s
end function

'' cum ar arăta într-o bibliotecă: un overload pentru fiecare tip
function ToText overload( byval x as long ) as string
	function = "L" + str( x )
end function
function ToText overload( byval x as double ) as string
	function = "D" + str( x )
end function
function ToText overload( byval x as boolean ) as string
	function = "B" + str( x )
end function
function ToText overload( byref x as const string ) as string
	function = "'" + x + "'"
end function

sub FromText overload( byref s as const string, byref x as long )
	x = vallng( s )
end sub
sub FromText overload( byref s as const string, byref x as double )
	x = val( s )
end sub
sub FromText overload( byref s as const string, byref x as boolean )
	x = (s = "true")
end sub
sub FromText overload( byref s as const string, byref x as string )
	x = s
end sub

function Dump( of T )( byref x as const T ) as string
	dim as string s
	static for each f in fieldsof( T )
		static if hasattr( f, Ignore ) = FALSE then
			static if f.IsArray then
				s += f.Name + "["
				for i as integer = lbound( fieldof( x, f ) ) to ubound( fieldof( x, f ) )
					s += ToText( fieldof( x, f )( i ) )
				next
				s += "];"
			else
				s += f.Name + "=" + ToText( fieldof( x, f ) ) + ";"
			end if
		end if
	next
	function = s
end function

function ReadField( of T )( byref x as T, byref key_ as const string, byref value as const string ) as boolean
	static for each f in fieldsof( T )
		static if (f.IsArray = FALSE) andalso (hasattr( f, Ignore ) = FALSE) then
			if( lcase( f.Name ) = lcase( key_ ) ) then
				FromText( value, fieldof( x, f ) )
				return TRUE
			end if
		end if
	next
	function = FALSE
end function

type Settings
	as long Count = 3
	as double Ratio = 1.5
	as boolean Visible = true
	as string Title = "t"
	[Ignore] as any ptr handle
	as long Recent( 0 to 2 )
end type

dim shared as integer evals
function Pick( byval p as Settings ptr ) as Settings ptr
	evals += 1
	function = p
end function

function MakePart( ) as Part
	function = Part( 30, 4 )
end function

function Dbl( byval x as long ) as long
	function = x * 2
end function
sub AddTen( byref x as long )
	x += 10
end sub
sub FillSquares( a( ) as short )
	for i as integer = lbound( a ) to ubound( a )
		a(i) = i * i
	next
end sub

SUITE( fbc_tests.structs.reflection_fields )

	'' fără metode, statice, constante, ENUM-uri și câmpurile adăugate de compilator
	TEST( names )
		CU_ASSERT_EQUAL( FieldNames( of Every )( ), _
			"A;camelCase;Text;U;Z;W;F;Arr;Matrix;Dyn;b1;b2;u1;u2;t1;t2;Inn;pNext;fn;sb;k;md;d;" )
		CU_ASSERT_EQUAL( FieldNames( of Part )( ), "p;q;" )
		CU_ASSERT_EQUAL( FieldNames( of Either )( ), "a;b;" )
		CU_ASSERT_EQUAL( FieldNames( of object )( ), "" )
	END_TEST

	TEST( bases )
		CU_ASSERT_EQUAL( FieldNames( of Derived )( ), "Id;extra;" )
		CU_ASSERT_EQUAL( AllNames( of Derived )( ), "Id;bName;Id;extra;" )
		CU_ASSERT_EQUAL( AllNames( of Derived2 )( ), "Id;bName;Id;extra;last;" )
		CU_ASSERT_EQUAL( AllNames( of Part )( ), "p;q;" )

		'' două câmpuri cu același nume: fiecare e al lui
		dim as Derived2 x
		dim as string s
		static for each f in fieldsof( Derived2, base )
			CU_ASSERT_EQUAL( cast( any ptr, @fieldof( x, f ) ) - cast( any ptr, @x ), f.Offset )
			static if issame( f.Type, long ) then
				fieldof( x, f ) += f.Index * 100
				s += str( fieldof( x, f ) ) + ";"
			end if
		next
		CU_ASSERT_EQUAL( s, "7;208;309;410;" )
		CU_ASSERT_EQUAL( cast( Base0 ptr, @x )->Id, 7 )
		CU_ASSERT_EQUAL( x.Kind( ), "Derived" )
	END_TEST

	TEST( facts )
		dim as string arrays, bits, consts, unions
		static for each f in fieldsof( Every )
			static if f.IsArray    then : arrays += f.Name + ";" : end if
			static if f.IsBitfield then : bits   += f.Name + ";" : end if
			static if f.IsConst    then : consts += f.Name + ";" : end if
			static if f.InUnion    then : unions += f.Name + ";" : end if
			CU_ASSERT_EQUAL( f.Size, sizeof( f.Type ) )
		next
		CU_ASSERT_EQUAL( arrays, "Arr;Matrix;Dyn;" )
		CU_ASSERT_EQUAL( bits, "b1;b2;" )
		CU_ASSERT_EQUAL( consts, "k;" )
		CU_ASSERT_EQUAL( unions, "u1;u2;t1;t2;" )

		static for each f in fieldsof( Either )
			CU_ASSERT( f.InUnion )
			CU_ASSERT_EQUAL( f.Offset, 0 )
		next

		dim as integer n
		static for each f in fieldsof( Colour )
			const I = f.Index
			dim as byte tmp( 0 to f.Offset )
			CU_ASSERT_EQUAL( I, n )
			CU_ASSERT_EQUAL( f.Offset, n )
			CU_ASSERT_EQUAL( ubound( tmp ), n )
			CU_ASSERT_EQUAL( f.Size, 1 )
			n += 1
		next
		CU_ASSERT_EQUAL( n, 3 )
	END_TEST

	TEST( types )
		dim as string s
		static for each f in fieldsof( Every )
			static if issame( f.Type, long ) then
				s += "long;"
			elseif issame( f.Type, string ) then
				s += "string;"
			elseif issame( f.Type, zstring * 8 ) then
				s += "zstring8;"
			elseif issame( f.Type, wstring * 9 ) then
				s += "wstring9;"
			elseif issame( f.Type, string * 5 ) then
				s += "string5;"
			elseif issame( f.Type, Every ptr ) then
				s += "ptr;"
			elseif issame( f.Type, function( byval as long ) as long ) then
				s += "fn;"
			elseif issame( f.Type, const long ) then
				s += "const;"
			elseif issame( f.Type, Mode ) then
				'' oriunde merge un tip
				dim as f.Type a = mOn
				dim as f.Type ptr pa = @a
				type Local_ as f.Type
				dim as Local_ c = *pa
				dim as Box( of f.Type ) bx
				bx.boxValue = cast( f.Type, 1 )
				var d = new f.Type
				*d = mOn
				if( (c = mOn) andalso (bx.boxValue = mOn) andalso (*d = mOn) ) then s += "enum;"
				delete d
			elseif issame( f.Type, Part ) then
				dim as f.Type a = f.Type( 2, 3 )
				s += "Part" + str( a.Sum( ) ) + str( f.Type( 4, 5 ).Sum( ) ) + ";"
				CU_ASSERT( hasattr( f.Type, Table ) = FALSE )
			end if
		next
		CU_ASSERT_EQUAL( s, "long;long;string;zstring8;wstring9;string5;long;string;long;Part59;ptr;fn;const;enum;" )
	END_TEST

	TEST( attributes )
		dim as string s
		static for each f in fieldsof( Every )
			static if hasattr( f, Key ) then
				s += f.Name + ":" + attrof( f, Key ).Name + str( attrof( f, Key ).Lo ) + ";"
			end if
			static if hasattr( f, Ignore ) then
				s += f.Name + "!;"
			end if
		next
		CU_ASSERT_EQUAL( s, "A:a3;camelCase:a3;Inn!;" )

		CU_ASSERT( hasattr( Every, Table ) )
		CU_ASSERT( hasattr( Every, Key ) = FALSE )
		CU_ASSERT( hasattr( Part, Table ) = FALSE )
		CU_ASSERT_EQUAL( attrof( Every, Table ).Name, "tot" )
	END_TEST

	TEST( generic_types )
		CU_ASSERT_EQUAL( FieldNames( of Box( of long ) )( ), "boxValue;pNext;items;" )
		CU_ASSERT_EQUAL( attrof( Box( of long ), Table ).Name, "cutie" )
		CU_ASSERT_EQUAL( attrof( Box( of string ), Table ).Name, "cutie" )

		dim as Box( of string ) b
		b.boxValue = "x"
		static for each f in fieldsof( Box( of string ) )
			static if hasattr( f, Key ) then
				CU_ASSERT( issame( f.Type, string ) )
				CU_ASSERT_EQUAL( attrof( f, Key ).Name + fieldof( b, f ), "valx" )
			elseif f.IsArray then
				fieldof( b, f )( 1 ) = "unu"
			end if
		next
		CU_ASSERT_EQUAL( b.items(1), "unu" )
	END_TEST

	TEST( read_and_write )
		dim as Every x, y
		dim as Every ptr px = @x
		x.A = 5 : y.A = 6

		static for each f in fieldsof( Every )
			static if f.Name = "A" then
				fieldof( x, f ) += 1000
				AddTen( fieldof( *px, f ) )
				swap fieldof( x, f ), fieldof( y, f )
				CU_ASSERT_EQUAL( fieldof( x, f ), 6 )
				CU_ASSERT_EQUAL( y.A, 1015 )
				CU_ASSERT( @fieldof( px[0], f ) = @x.A )
				*@fieldof( x, f ) = 1
				CU_ASSERT_EQUAL( x.A, 1 )
			elseif f.Name = "Text" then
				fieldof( x, f ) &= "!"
				fieldof( x, f )[0] = asc( "T" )
				CU_ASSERT_EQUAL( fieldof( x, f ), "Txt!" )
				CU_ASSERT_EQUAL( len( fieldof( x, f ) ), 4 )
				CU_ASSERT_EQUAL( fieldof( x, f )[1], asc( "x" ) )
			elseif f.Name = "Z" then
				fieldof( x, f ) = "abcdefghijk"
				CU_ASSERT_EQUAL( fieldof( x, f ), "abcdefg" )
			elseif f.IsBitfield then
				fieldof( x, f ) = 6
				fieldof( x, f ) -= 1
				CU_ASSERT_EQUAL( fieldof( x, f ), 5 )
			elseif f.Name = "Inn" then
				fieldof( x, f ).p = 5
				fieldof( x, f ).q += 6
				CU_ASSERT_EQUAL( fieldof( x, f ).Sum( ), 11 )
				with fieldof( x, f )
					.p = 50
				end with
				CU_ASSERT_EQUAL( x.Inn.p, 50 )
				static for each g in fieldsof( f.Type )
					fieldof( fieldof( x, f ), g ) = 3
				next
				CU_ASSERT_EQUAL( x.Inn.Sum( ), 6 )
			elseif f.Name = "pNext" then
				fieldof( x, f ) = @y
				fieldof( x, f )->camelCase = 78
				CU_ASSERT_EQUAL( y.camelCase, 78 )
				CU_ASSERT_EQUAL( fieldof( x, f )->camelCase, 78 )
			elseif f.Name = "fn" then
				fieldof( x, f ) = @Dbl
				CU_ASSERT_EQUAL( fieldof( x, f )( 21 ), 42 )
			elseif f.Name = "sb" then
				fieldof( x, f ) = @AddTen
				dim as long n = 1
				fieldof( x, f )( n )
				CU_ASSERT_EQUAL( n, 11 )
			elseif f.Name = "k" then
				CU_ASSERT_EQUAL( fieldof( x, f ), 11 )
			end if
		next
		CU_ASSERT_EQUAL( x.b1 + x.b2, 10 )
	END_TEST

	TEST( arrays )
		dim as Every x
		static for each f in fieldsof( Every )
			static if f.Name = "Arr" then
				FillSquares( fieldof( x, f )( ) )
				fieldof( x, f )( 1 ) += 5
				CU_ASSERT_EQUAL( lbound( fieldof( x, f ) ), 1 )
				CU_ASSERT_EQUAL( ubound( fieldof( x, f ) ), 3 )
				CU_ASSERT_EQUAL( x.Arr(1) * 100 + x.Arr(2) * 10 + x.Arr(3), 649 )
			elseif f.Name = "Matrix" then
				CU_ASSERT_EQUAL( ubound( fieldof( x, f ), 2 ), 2 )
				fieldof( x, f )( 1, 2 ) = 12
				CU_ASSERT_EQUAL( x.Matrix(1, 2), 12 )
			elseif f.Name = "Dyn" then
				redim fieldof( x, f )( 0 to 2 )
				fieldof( x, f )( 2 ) = "doi"
				redim preserve fieldof( x, f )( 0 to 4 )
				CU_ASSERT_EQUAL( ubound( x.Dyn ), 4 )
				CU_ASSERT_EQUAL( fieldof( x, f )( 2 ), "doi" )
				erase fieldof( x, f )
				CU_ASSERT_EQUAL( ubound( x.Dyn ), -1 )
			end if
		next
	END_TEST

	TEST( through_overloads )
		dim as Settings s
		s.Recent(1) = 4
		CU_ASSERT_EQUAL( Dump( s ), "Count=L3;Ratio=D1.5;Visible=Btrue;Title='t';Recent[L0L4L0];" )
		CU_ASSERT( ReadField( s, "count", "12" ) )
		CU_ASSERT( ReadField( s, "RATIO", "2.25" ) )
		CU_ASSERT( ReadField( s, "Visible", "false" ) )
		CU_ASSERT( ReadField( s, "Title", "alt" ) )
		CU_ASSERT( ReadField( s, "handle", "1" ) = FALSE )
		CU_ASSERT_EQUAL( Dump( s ), "Count=L12;Ratio=D2.25;Visible=Bfalse;Title='alt';Recent[L0L4L0];" )
	END_TEST

	'' obiectul se evaluează o dată la fiecare fieldof( )
	TEST( the_object )
		dim as Settings s( 0 to 1 )
		evals = 0
		static for each f in fieldsof( Settings )
			static if f.Name = "Count" then
				fieldof( *Pick( @s(1) ), f ) = 44
				CU_ASSERT_EQUAL( evals, 1 )
				CU_ASSERT_EQUAL( fieldof( s( evals ), f ), 44 )
			end if
		next

		dim as long n
		static for each f in fieldsof( Part )
			n = n * 100 + fieldof( MakePart( ), f )
		next
		CU_ASSERT_EQUAL( n, 3004 )
	END_TEST

	TEST( access )
		dim as Hidden h
		CU_ASSERT_EQUAL( h.Names( ), "pub0;priv1;prot2;" )
		CU_ASSERT_EQUAL( h.Total( ), 6 )
		CU_ASSERT_EQUAL( Hidden.Get( h ), "123" )

		'' din afară, doar ce e public
		CU_ASSERT_EQUAL( FieldNames( of HiddenPlain )( ), "pub;" )
		dim as HiddenChild c
		CU_ASSERT_EQUAL( c.Names( ), "pub;prot;own;" )
	END_TEST

	TEST( inside_lambda )
		dim as function( ) as string fn( 0 to 2 )
		static for each f in fieldsof( Colour )
			fn( f.Index ) = function( ) as string
				return f.Name + str( f.Index ) + str( sizeof( f.Type ) )
			end function
		next
		CU_ASSERT_EQUAL( fn(0)( ) + fn(1)( ) + fn(2)( ), "r01g11b21" )

		dim as Every x
		static for each f in fieldsof( Every )
			static if f.Name = "Dyn" then
				var grow = sub[ byref x ]( byval n as long )
					redim fieldof( x, f )( 0 to n )
					fieldof( x, f )( n ) = f.Name
				end sub
				grow( 2 )
			end if
		next
		CU_ASSERT_EQUAL( ubound( x.Dyn ), 2 )
		CU_ASSERT_EQUAL( x.Dyn(2), "Dyn" )
	END_TEST

	namespace NotReserved
		function fieldof( byval a as long, byval b as long ) as long
			function = a + b
		end function

		type T
			fieldsof as long
			fieldof as long
			base as long
		end type

		function f( ) as long
			dim as long fieldsof = 1
			dim as T a
			a.fieldof = 2
			a.fieldsof = 3
			function = fieldsof + a.fieldof + a.fieldsof + fieldof( 10, 20 )
		end function
	end namespace

	TEST( not_reserved )
		CU_ASSERT_EQUAL( NotReserved.f( ), 36 )
		CU_ASSERT_EQUAL( FieldNames( of NotReserved.T )( ), "fieldsof;fieldof;base;" )

		redim fieldof( 1 to 3 ) as long
		fieldof( 2 ) = 5
		CU_ASSERT_EQUAL( ubound( fieldof ) + fieldof( 2 ), 8 )
	END_TEST

END_SUITE
