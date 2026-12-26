'' reflection la compilare: static if, static for each v in enumof( E ),
'' hasattr, attrof, issame și atributele declarate în program
''
'' Erorile sunt verificate în tests/errors/reflection-errors.bas.

#include "fbcunit.bi"

#if __FB_ATTRIBUTES__ < 2
	#error "__FB_ATTRIBUTES__"
#endif

type Text attribute
	Value as string
	Length as long = 50
	as boolean Visible = true, Extra = false
	Factor as double = 1.5
end type

namespace RefNs
	type Hidden attribute
	end type

	type Column attribute
		dim Name as string = ""
		Kind as integer = -1
	end type

	enum Mode
		mA = 1
		[Hidden] mB
		mC = 7
	end enum
end namespace

[Text( "nivel" )]
enum Level
	[Text( "TRACE" )] LEVEL_TRACE = 0
	[Text( "DEBUG", 20 )] LEVEL_DEBUG
	[Text( Factor = 3, Value = "IN" + "FO", Visible = false ), RefNs.Hidden]
	Level_Info
	level_none
end enum

enum Repeated
	repA = 1
	repB = 1
	repC = 2
end enum

enum Negative
	negA = -2
	negB
	negC = 2000000000
end enum

extern "C"
	enum InExternC
		ec_one
		[RefNs.Column( Kind = 4 )] ec_two
	end enum
end extern

type Holder
	enum Kind explicit
		kOne
		[RefNs.Column( "doi", 2 )] kTwo = 5
	end enum
	x as long
	declare function KindName( byval k as Kind ) as string
end type

function Holder.KindName( byval k as Kind ) as string
	static for each v in enumof( Kind )
		if( k = v.Value ) then return v.Name
	next
	function = "?"
end function

'' textul din atribut, altfel numele, altfel numărul
function EnumText( of E )( byval x as E ) as string
	static for each v in enumof( E )
		static if hasattr( v, Text ) then
			if( x = v.Value ) then return attrof( v, Text ).Value
		else
			if( x = v.Value ) then return v.Name
		end if
	next
	function = "?" + str( clngint( x ) )
end function

function JoinNames( of E )( ) as string
	dim as string s
	static for each v in enumof( E )
		s += v.Name + "=" + str( clngint( v.Value ) ) + ";"
	next
	function = s
end function

function LevelNameByHand( byval x as Level ) as string
	select case( x )
	case LEVEL_TRACE : function = "TRACE"
	case LEVEL_DEBUG : function = "DEBUG"
	case Level_Info  : function = "INFO"
	case level_none  : function = "level_none"
	case else        : function = "?" + str( clngint( x ) )
	end select
end function

function TypeText( of T )( ) as string
	static if issame( T, long ) then
		dim as long q = 5
		function = "long" + str( q )
	elseif issame( T, string ) then
		'' ramura cu q as long nu se compilează, deci nici nu se dublează
		dim as string q = "s"
		function = "string" + q
	elseif issame( T, Holder ) then
		dim as T q
		q.x = 3
		function = "Holder" + str( q.x )
	else
		dim as T q
		q.acest_camp_nu_exista( ( = 1
		function = "altul"
	end if
end function

'' la nivel de modul: declarații condiționate
static if sizeof( any ptr ) = 8 then
	const PTR_BITS = 64
	function PtrText( ) as string
		function = "64"
	end function
else
	const PTR_BITS = 32
	function PtrText( ) as string
		function = "32"
	end function
end if

static if FALSE then
	nimic din ce e aici nu are sens ( [ { ' end if
	rem end if
	if x then
		"end if"
	else
	end if
	if a then b else c
	if a then b else c end if
	sub Neterminat(
elseif TRUE then
	const CHOSEN = 2
elseif acest_nume_nu_exista then
	const CHOSEN = 3
else
	const CHOSEN = 4
end if

dim shared as integer dtors
type Counted
	n as integer
	declare destructor( )
end type
destructor Counted( )
	dtors += 1
end destructor

SUITE( fbc_tests.structs.reflection )

	TEST( names_and_values )
		CU_ASSERT_EQUAL( JoinNames( of Level )( ), "LEVEL_TRACE=0;LEVEL_DEBUG=1;Level_Info=2;level_none=3;" )
		CU_ASSERT_EQUAL( JoinNames( of Repeated )( ), "repA=1;repB=1;repC=2;" )
		CU_ASSERT_EQUAL( JoinNames( of Negative )( ), "negA=-2;negB=-1;negC=2000000000;" )
		CU_ASSERT_EQUAL( JoinNames( of RefNs.Mode )( ), "mA=1;mB=2;mC=7;" )
		CU_ASSERT_EQUAL( JoinNames( of InExternC )( ), "ec_one=0;ec_two=1;" )
		CU_ASSERT_EQUAL( JoinNames( of Holder.Kind )( ), "kOne=0;kTwo=5;" )

		dim as Holder h
		CU_ASSERT_EQUAL( h.KindName( Holder.Kind.kTwo ), "kTwo" )
		CU_ASSERT_EQUAL( h.KindName( cast( Holder.Kind, 9 ) ), "?" )
	END_TEST

	TEST( same_as_by_hand )
		for i as integer = -1 to 5
			dim as Level x = cast( Level, i )
			CU_ASSERT_EQUAL( EnumText( x ), LevelNameByHand( x ) )
		next
	END_TEST

	TEST( attributes_of_values )
		dim as string s
		static for each v in enumof( Level )
			static if hasattr( v, Text ) then
				s += attrof( v, Text ).Value + str( attrof( v, Text ).Length ) + _
				     str( attrof( v, Text ).Visible ) + str( attrof( v, text ).factor )
			end if
			s += iif( hasattr( v, RefNs.Hidden ), "*;", ";" )
		next
		CU_ASSERT_EQUAL( s, "TRACE50true1.5;DEBUG20true1.5;INFO50false3*;;" )

		CU_ASSERT( hasattr( Level, Text ) )
		CU_ASSERT_EQUAL( attrof( Level, Text ).Value, "nivel" )
		CU_ASSERT( hasattr( Repeated, Text ) = FALSE )
		CU_ASSERT( hasattr( Holder, Text ) = FALSE )
		CU_ASSERT( hasattr( long, Text ) = FALSE )
		CU_ASSERT( hasattr( Level ptr, Text ) = FALSE )
		CU_ASSERT( hasattr( Level, deprecated ) = FALSE )

		using RefNs
		static for each v in enumof( InExternC )
			static if hasattr( v, Column ) then
				CU_ASSERT_EQUAL( v.Value, ec_two )
				CU_ASSERT_EQUAL( attrof( v, Column ).Kind, 4 )
				CU_ASSERT_EQUAL( len( attrof( v, Column ).Name ), 0 )
			end if
		next
	END_TEST

	TEST( values_are_constants )
		dim as integer sum
		static for each v in enumof( RefNs.Mode )
			const K = v.Value * 2
			dim as byte arr( 0 to K )
			static as integer st = v.Value
			sum += ubound( arr ) + st
			select case( sum )
			case v.Value * 3
				sum += 100
			end select
		next
		CU_ASSERT_EQUAL( sum, 130 )
	END_TEST

	TEST( nested )
		dim as string s
		for i as integer = 1 to 2
			static for each v in enumof( Repeated )
				if( v.Value = 2 ) then
					for j as integer = 1 to 5
						if( j = 2 ) then continue for
						if( j = 4 ) then exit for
						s += str( j )
					next j
				end if
				for a as integer = 1 to 1 : for b as integer = 1 to 1 : s += "." : next b, a
				static for each w in enumof( RefNs.Mode ) : s += str( clng( w.Value ) ) : next
				'' aceeași variabilă, din nou
				static for each v in enumof( InExternC )
					static if v.Value = 1 then
						s += v.Name
					end if
				next
			next
		next
		CU_ASSERT_EQUAL( s, "." + "127ec_two" + "." + "127ec_two" + "13." + "127ec_two" + _
		                    "." + "127ec_two" + "." + "127ec_two" + "13." + "127ec_two" )

		if( TRUE ) then static for each v in enumof( Repeated ) : s = v.Name : next
		CU_ASSERT_EQUAL( s, "repC" )
	END_TEST

	TEST( inside_lambda )
		dim as function( ) as string f( 0 to 3 )
		dim as integer n

		static for each v in enumof( Level )
			f(n) = function( ) as string
				static if hasattr( v, Text ) then
					return attrof( v, Text ).Value
				else
					return v.Name + str( clng( v.Value ) )
				end if
			end function
			n += 1
		next
		CU_ASSERT_EQUAL( f(0)( ) + f(1)( ) + f(2)( ) + f(3)( ), "TRACEDEBUGINFOlevel_none3" )

		f(0) = function( ) as string
			dim as string s
			static for each v in enumof( Repeated )
				s += v.Name
			next
			return s
		end function
		CU_ASSERT_EQUAL( f(0)( ), "repArepBrepC" )
	END_TEST

	private function hEarly( byval k as RefNs.Mode ) as string
		static for each v in enumof( RefNs.Mode )
			dim as Counted c
			c.n = v.Value
			if( k = v.Value ) then return v.Name
		next
		function = ""
	end function

	TEST( scopes )
		dtors = 0
		CU_ASSERT_EQUAL( hEarly( RefNs.mB ), "mB" )
		CU_ASSERT_EQUAL( dtors, 2 )
		CU_ASSERT_EQUAL( hEarly( cast( RefNs.Mode, 0 ) ), "" )
		CU_ASSERT_EQUAL( dtors, 5 )

		'' variabila buclei ascunde ce are deja numele ei
		dim as integer v = 77
		static for each v in enumof( Repeated )
			CU_ASSERT( len( v.Name ) = 4 )
		next
		CU_ASSERT_EQUAL( v, 77 )
	END_TEST

	TEST( static_if )
		CU_ASSERT_EQUAL( TypeText( of long )( ), "long5" )
		CU_ASSERT_EQUAL( TypeText( of string )( ), "strings" )
		CU_ASSERT_EQUAL( TypeText( of Holder )( ), "Holder3" )
		CU_ASSERT_EQUAL( PTR_BITS, sizeof( any ptr ) * 8 )
		CU_ASSERT_EQUAL( PtrText( ), str( PTR_BITS ) )
		CU_ASSERT_EQUAL( CHOSEN, 2 )
	END_TEST

	TEST( same_type )
		type LongAlias as long
		CU_ASSERT( issame( long, LongAlias ) )
		CU_ASSERT( issame( long, integer ) = FALSE )
		CU_ASSERT( issame( long, ulong ) = FALSE )
		CU_ASSERT( issame( long, const long ) = FALSE )
		CU_ASSERT( issame( long ptr, long ) = FALSE )
		CU_ASSERT( issame( Holder ptr, Holder ptr ) )
		CU_ASSERT( issame( Holder, Counted ) = FALSE )
		CU_ASSERT( issame( Level, Repeated ) = FALSE )
		CU_ASSERT( issame( string * 8, string * 8 ) )
		CU_ASSERT( issame( string * 8, string * 9 ) = FALSE )
		CU_ASSERT( issame( function( as long ) as long, function( byval x as long ) as long ) )
		CU_ASSERT( issame( function( as long ) as long, function( byref as long ) as long ) = FALSE )
	END_TEST

	namespace NotReserved
		function issame( byval a as long, byval b as long ) as long
			function = a + b
		end function

		type attribute
			attribute as long
			value as long
		end type

		function f( ) as long
			dim as long enumof = 1, hasattr = 2, attrof = 3, each = 5
			dim as attribute a
			a.attribute = 4
			function = enumof + hasattr + attrof + a.attribute + each + issame( 10, 20 )
		end function
	end namespace

	'' comentariile nu fac parte din corp, nici cele de un singur cuvânt
	TEST( comments )
		dim as integer n
		static for each v in enumof( Repeated ) 'next
			n += 1 'next
			rem next
			'' next #if 0
			static if v.Value = 2 then 'else
				n += 10 'endif
			else 'endif
				rem endif
			end if 'abc
		next 'abc
		CU_ASSERT_EQUAL( n, 13 )
	END_TEST

	TEST( not_reserved )
		CU_ASSERT_EQUAL( NotReserved.f( ), 45 )
	END_TEST

END_SUITE
