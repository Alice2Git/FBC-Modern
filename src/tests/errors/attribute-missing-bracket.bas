'' ']' uitat după un atribut: o singură eroare, declarația se vede mai departe
''
'' Fiecare #print e urmat de eroarea cazului lui.

type Text attribute
	Value as string
end type

#print === FUNCTION ===
[must_use function F( ) as long
	return 1
end function
print F( )

#print === END OF LINE ===
[must_use
function G( ) as long
	return 1
end function
print G( )

#print === ENUM constants ===
enum E
	[Text( "x" ) one
	[Text( "y" ) two = 5, three
end enum
print one, two, three

#print === field ===
type T
	[deprecated( "x" ) a as long
	b as long
end type
print sizeof( T )

#print === something else before the bracket ===
[must_use 5] function H( ) as long
	return 1
end function
[must_use for] function I( ) as long
	return 1
end function
print H( ), I( )
