
Entity :: struct
{
	model: Model;

	Components: Table(*Type_Info_Struct, u32);
}

#import, file "Model.jai";

#import "Hash_Table";
