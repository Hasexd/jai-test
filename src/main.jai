
main :: () {
	glfwInitResult := glfwInit();

	if !glfwInitResult 
		print("GLFW initialization failed!\n");
	
	defer glfwTerminate();
	
	random_seed(cast,trunc(u64) to_nanoseconds(current_time_monotonic()));

	app: App;
	AppInit(*app);
	defer glfwDestroyWindow(app.Window);


	// imgui setup
	
	imGuiContext := CreateContext();

	imGuiIniFile := tprint("%/../imgui.ini", #filepath);
	LoadIniSettingsFromDisk(to_c_string(imGuiIniFile));

	imGuiIO := GetIO();
	imGuiIO.IniFilename = null;
	imGuiIO.ConfigFlags_ |= .DockingEnable;

	imGuiStyle := GetStyle();
	StyleColorsDark();
	
	imGuiStyle.FrameRounding = 3.0;
	imGuiStyle.GrabRounding = 3.0;

	ImGui_ImplGlfw_Init(app.Window, true);

	defer DestroyContext(imGuiContext);
	defer SaveIniSettingsToDisk(to_c_string(imGuiIniFile));
	defer ImGui_ImplGlfw_Shutdown();

	objectShader: Shader;
	ShaderInit(*objectShader, "object.vert", "object.frag");

	vpBuffer := _CreateVPBuffer(0);
	vp := VP.{
		CameraGetViewMatrix(*app.MainCamera),
		CameraGetProjectionMatrix(*app.MainCamera, cast(float32) app.Width / cast(float32) app.Height)
	};

	renderFramebuffers: Table(RenderFramebufferType, RenderFramebuffer);
	_CreateRenderFramebuffers(*app, *renderFramebuffers, app.Width, app.Height);

	// sun
	sunColor := Vector3.{ 1.0, 0.96, 0.88 };
	dirLight := MakeDirLight(Vector3.{ -0.3, -0.5, -1.0 }, sunColor);
	dirLight.Ambient = sunColor * 0.3;
	dirLight.Diffuse = sunColor;
	dirLight.Specular = sunColor;

	defaultMaterial := Material.{ Vector3.{ 0.8, 0.8, 0.8 }, Vector3.{ 0.8, 0.8, 0.8 },
		Vector3.{ 0.2, 0.2, 0.2 }, 32.0 };

	now := glfwGetTime();
	last := glfwGetTime();
	deltaTime: float32 = 0.0;
	fps: u32 = 0;
	
	entity: Entity;
	EntityInit(*entity, "Player");

	AddComponent(*app.ECS, entity.ID, Transform);
	AddComponent(*app.ECS, entity.ID, Model);

	entityTransform := GetComponent(*app.ECS, entity.ID, Transform);
	entityTransform.* = Transform.{ Vector3.{0.0, 0.0, 0.0}, Vector3.{0.0, 0.0, 0.0}, Vector3.{1.0, 1.0, 1.0}};

	entityModel := GetComponent(*app.ECS, entity.ID, Model);
	ModelInit(entityModel, "gangster.fbx");

	glClearColor(0.0, 0.0, 0.0, 1.0);

	lastWidth := app.Width;
	lastHeight := app.Height;
	while !glfwWindowShouldClose(app.Window) 
	{
		now = glfwGetTime();
		deltaTime = cast(float32) (now - last);
		last = now;
		fps = cast(u32) (1 / deltaTime);

		//print("%\n", fps);
		
		// events
		glfwPollEvents();

		if glfwGetKey(app.Window, GLFW_KEY_W) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .FORWARD, deltaTime);
		if glfwGetKey(app.Window, GLFW_KEY_S) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .BACKWARD, deltaTime);
		if glfwGetKey(app.Window, GLFW_KEY_A) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .LEFT, deltaTime);
		if glfwGetKey(app.Window, GLFW_KEY_D) == GLFW_PRESS CameraProcessKeyboard(*app.MainCamera, .RIGHT, deltaTime);
		
		_UpdateCameraBuffers(*app, *vp, vpBuffer);
		
		// ui
		ImGui_ImplGlfw_NewFrame(app.Window);
		NewFrame();

		DockSpaceOverViewport(0, GetMainViewport());
		
		mainFramebuffer := table_find_pointer(*renderFramebuffers, .MAIN);

		PushStyleVar(.WindowPadding, ImVec2.{0, 0});
		Begin("Viewport");
		PopStyleVar();
		
		viewportDims := GetContentRegionAvail();

		if (lastWidth != cast(u32) viewportDims.x && viewportDims.x != 0.0) ||
			(lastHeight != cast(u32) viewportDims.y && viewportDims.y != 0.0)
		{
			_RecreateRenderFramebuffers(*app, *renderFramebuffers, xx viewportDims.x, xx viewportDims.y);
			lastWidth = cast(u32) viewportDims.x;
			lastHeight = cast(u32) viewportDims.y;
		}
		
		app.HoversMainViewport = IsWindowHovered();

		texRef: ImTextureRef;
		texRef._TexID = cast(ImTextureID) mainFramebuffer.Texture;
		
		Image(texRef, viewportDims, ImVec2.{0, 1}, ImVec2.{1, 0});
		End();

		Begin("Graphics settings");
		End();

		Render();

		// render
		glBindFramebuffer(GL_FRAMEBUFFER, mainFramebuffer.Framebuffer);

		glEnable(GL_DEPTH_TEST);
		glClear(GL_COLOR_BUFFER_BIT | GL_DEPTH_BUFFER_BIT);

		ShaderUse(*objectShader);
		ShaderSetMat4(*objectShader, "model", Matrix4_Identity);
		ShaderSetVec3(*objectShader, "viewPos", app.MainCamera.Position);
		ShaderSetDirLight(*objectShader, *dirLight);
		ShaderSetMaterial(*objectShader, *defaultMaterial);
		
		ShaderSetMat4(*objectShader, "model", GetModelMatrix(entityTransform));
		ModelDraw(entityModel, *objectShader);

		glBindFramebuffer(GL_FRAMEBUFFER, 0);

		ImGui_ImplGlfw_RenderDrawLists(GetDrawData());
		glfwSwapBuffers(app.Window);
	}
}

_RecreateRenderFramebuffers :: (app: *App, renderFramebuffers: *Table(RenderFramebufferType, RenderFramebuffer),
	newWidth: u32, newHeight: u32)
{
	mainFramebuffer := table_find_pointer(renderFramebuffers, .MAIN);

	glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, mainFramebuffer.Texture);
	glTexImage2DMultisample(GL_TEXTURE_2D_MULTISAMPLE, app.Settings.MSAASamples, GL_RGBA8, newWidth, newHeight, GL_TRUE);
	glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, 0);

	glBindRenderbuffer(GL_RENDERBUFFER, mainFramebuffer.DepthRenderBuffer);
	glRenderbufferStorageMultisample(GL_RENDERBUFFER, app.Settings.MSAASamples, GL_DEPTH_COMPONENT24, newWidth, newHeight);
	glBindRenderbuffer(GL_RENDERBUFFER, 0);
}

_CreateRenderFramebuffers :: (app: *App, renderFramebuffers: *Table(RenderFramebufferType, RenderFramebuffer),
	width: u32, height: u32)
{
	table_add(renderFramebuffers, .HDR_MULTISAMPLED, RenderFramebuffer.{});
	table_add(renderFramebuffers, .RESOLVE, RenderFramebuffer.{});


	for renderFramebuffers
	{
		key, value := it_index, it;

		glGenFramebuffers(1, *value.Framebuffer);
		glBindFramebuffer(GL_FRAMEBUFFER, value.Framebuffer);
		glGenTextures(1, value.Texture);
		glGenRenderbuffers(1, *value.DepthRenderBuffer);
		glBindRenderbuffer(GL_RENDERBUFFER, value.DepthRenderBuffer);

		if key == .HDR_MULTISAMPLED
		{
			glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, value.Texture);
			glTexImage2DMultisample(GL_TEXTURE_2D_MULTISAMPLE, app.Settings.MSAASamples, GL_RGBA16F, width, height, GL_TRUE);
			glRenderbufferStorageMultisample(GL_RENDERBUFFER, app.Settings.MSAASamples, GL_DEPTH_COMPONENT24, width, height);
		}
		else
		{
			glBindTexture(GL_TEXTURE_2D, value.Texture);
			glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, width, height, 0, GL_RGBA8, GL_UNSIGNED_BYTE, null);
			glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH_COMPONENT24, width, height);
		}

		glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, mainFramebuffer.DepthRenderBuffer);
		glFramebufferTexture(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, mainFramebuffer.Texture, 0);

		drawBuffers := u32.[ GL_COLOR_ATTACHMENT0 ];

		glDrawBuffers(drawBuffers.count, drawBuffers.data);

		if glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE
		{
			print("Something has gone wrong while creating the render framebuffers (%), exiting.\n", 
				glCheckFramebufferStatus(GL_FRAMEBUFFER));
			exit(1);
		}
		
		if key == .HDR_MULTISAMPLED
			glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, 0);
		else
			glBindTexture(GL_TEXTURE_2D, 0);

		glBindRenderbuffer(GL_RENDERBUFFER, 0);
		glBindFramebuffer(GL_FRAMEBUFFER, 0);
	}
}

_UpdateCameraBuffers :: (app: *App, vp: *VP, vpBuffer: u32)
{
	aspect: float32 = 1.0;
	if app.Height > 0
		aspect = cast(float32) app.Width / cast(float32) app.Height;

	vp.View = CameraGetViewMatrix(*app.MainCamera);
	vp.Projection = CameraGetProjectionMatrix(*app.MainCamera, aspect);

	_UpdateVPBuffer(vpBuffer, vp);
}

_CreateVPBuffer :: (binding: u32) -> u32
{
	buffer: u32 = 0;

	glGenBuffers(1, *buffer);
	glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
	glBufferData(GL_SHADER_STORAGE_BUFFER, size_of(VP), null, GL_DYNAMIC_DRAW);
	glBindBufferBase(GL_SHADER_STORAGE_BUFFER, binding, buffer);

	return buffer;
}

_UpdateVPBuffer :: (buffer: u32, vp: *VP)
{
	view := transpose(vp.View);
	projection := transpose(vp.Projection);

	transposedVP := VP.{
		view,
		projection
	};

	glBindBuffer(GL_SHADER_STORAGE_BUFFER, buffer);
	glBufferSubData(GL_SHADER_STORAGE_BUFFER, 0, size_of(VP), *transposedVP);
}

RenderFramebufferType :: enum
{
	HDR_MULTISAMPLED;
	RESOLVE;
}

RenderFramebuffer :: struct
{
	Framebuffer: u32;
	Texture: u32;
	DepthRenderBuffer: u32;
}

VP :: struct
{
	View: Matrix4;
	Projection: Matrix4;
}

#load "imgui_glfw_gl.jai";
#load "ECS.jai";
#load "App.jai";

#import, file "Mesh.jai";
#import, file "Shader.jai";
#import, file "Camera.jai";
#import, file "Assimp.jai";
#import, file "Light.jai";
#import, file "Texture.jai";
#import, file "Transform.jai";
#import, file "Model.jai";
#import, file "Entity.jai";

#import,dir "../libs/ImGui";

#import "Basic";
#import "GL";
#import "Math";
#import "Random";
#import "Hash_Table";
#import "String";
