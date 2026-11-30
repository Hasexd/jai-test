
Entity :: struct
{
	ID: u32;
	Name: string = "";
	Components: Table(*Type_Info_Struct, u32);
}

EntityInit :: (self: *Entity, name: string = "")
{
	self.ID = cast,trunc(u32) random_get();
	self.Name = name;
}

#import, file "Model.jai";

#import "Hash_Table";
#import "Random";
