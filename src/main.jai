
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

	tonemappingShader: Shader;
	ShaderInit(*tonemappingShader, "tonemap.comp");

	vpBuffer := _CreateVPBuffer(0);
	vp := VP.{
		CameraGetViewMatrix(*app.MainCamera),
		CameraGetProjectionMatrix(*app.MainCamera, cast(float32) app.Width / cast(float32) app.Height)
	};

	maxMSAASamples := _QueryMaxSamples();
	app.Settings.MSAASamples = maxMSAASamples;

	renderTargets: RenderTargets;
	_CreateRenderTargets(*renderTargets, app.Width, app.Height, app.Settings.MSAASamples);

	sampleOptions: [..] u32;
	defer array_free(sampleOptions);

	sampleCount: u32 = 1;
	while sampleCount <= maxMSAASamples
	{
		array_add(*sampleOptions, sampleCount);
		sampleCount *= 2;
	}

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
		
		// draw ui
		ImGui_ImplGlfw_NewFrame(app.Window);
		NewFrame();

		DockSpaceOverViewport(0, GetMainViewport());
		
		_DrawImGui(*app, *renderTargets, *sampleOptions, *lastWidth, *lastHeight);
		
		Render();

		// render to hdr texture
		glBindFramebuffer(GL_FRAMEBUFFER, renderTargets.Framebuffer);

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

		// hdr -> resolve tonemap

		ShaderUse(*tonemappingShader);
		glActiveTexture(GL_TEXTURE0);
		glBindTexture(GL_TEXTURE_2D_MULTISAMPLE, renderTargets.HdrColor.ID);
		glBindImageTexture(0, renderTargets.Output.ID, 0, GL_FALSE, 0, GL_WRITE_ONLY, GL_RGBA8);

		ShaderSetFloat(*tonemappingShader, "uExposure", 1.0);

		glDispatchCompute((lastWidth + 15) / 16, (lastHeight + 15) / 16, 1);
		glMemoryBarrier(GL_TEXTURE_FETCH_BARRIER_BIT);
		
		// final stuff
		ImGui_ImplGlfw_RenderDrawLists(GetDrawData());
		glfwSwapBuffers(app.Window);
	}
}

_DrawImGui :: (app: *App, renderTargets: *RenderTargets, sampleOptions: *[..] u32, lastWidth: *u32, lastHeight: *u32)
{
	PushStyleVar(.WindowPadding, ImVec2.{0, 0});
	Begin("Viewport");
	PopStyleVar();
		
	viewportDims := GetContentRegionAvail();

	if (lastWidth.* != cast(u32) viewportDims.x && viewportDims.x != 0.0) ||
		(lastHeight.* != cast(u32) viewportDims.y && viewportDims.y != 0.0)
	{
		_ResizeRenderTargets(renderTargets, xx viewportDims.x, xx viewportDims.y, app.Settings.MSAASamples);
		lastWidth.* = cast(u32) viewportDims.x;
		lastHeight.* = cast(u32) viewportDims.y;
	}
		
	app.HoversMainViewport = IsWindowHovered();

	texRef: ImTextureRef;
	texRef._TexID = cast(ImTextureID) renderTargets.Output.ID;
		
	Image(texRef, viewportDims, ImVec2.{0, 1}, ImVec2.{1, 0});
	End();

	Begin("Graphics settings");

	if BeginCombo("MSAA", temp_c_string(tprint("%x", app.Settings.MSAASamples)))
	{
		for sampleOptions.*
		{
			selected := it == app.Settings.MSAASamples;

			if Selectable(temp_c_string(tprint("%x", it)), selected)
			{
				app.Settings.MSAASamples = it;
				_ResizeRenderTargets(renderTargets, lastWidth.*, lastHeight.*, it);
			}

			if selected
				SetItemDefaultFocus();
		}
		EndCombo();
	}

	End();
}

_AllocateRenderTargets :: (rt: *RenderTargets, width: u32, height: u32, samples: u32)
{
	TextureAllocateMultisample(*rt.HdrColor, width, height, samples, GL_RGBA16F);

	glBindRenderbuffer(GL_RENDERBUFFER, rt.Depth);
	glRenderbufferStorageMultisample(GL_RENDERBUFFER, xx samples, GL_DEPTH_COMPONENT24, xx width, xx height);
	glBindRenderbuffer(GL_RENDERBUFFER, 0);

	TextureAllocate2D(*rt.Output, width, height, GL_RGBA8, GL_RGBA, GL_UNSIGNED_BYTE);
}

_CheckRenderTargets :: (rt: *RenderTargets)
{
	glBindFramebuffer(GL_FRAMEBUFFER, rt.Framebuffer);
	status := glCheckFramebufferStatus(GL_FRAMEBUFFER);
	glBindFramebuffer(GL_FRAMEBUFFER, 0);

	if status != GL_FRAMEBUFFER_COMPLETE
	{
		print("Render framebuffer incomplete (%), exiting.\n", status);
		exit(1);
	}
}

_CreateRenderTargets :: (rt: *RenderTargets, width: u32, height: u32, samples: u32)
{
	glGenFramebuffers(1, *rt.Framebuffer);
	glGenTextures(1, *rt.HdrColor.ID);
	glGenRenderbuffers(1, *rt.Depth);
	glGenTextures(1, *rt.Output.ID);

	_AllocateRenderTargets(rt, width, height, samples);

	glBindTexture(GL_TEXTURE_2D, rt.Output.ID);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
	glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
	glBindTexture(GL_TEXTURE_2D, 0);

	glBindFramebuffer(GL_FRAMEBUFFER, rt.Framebuffer);
	glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D_MULTISAMPLE, rt.HdrColor.ID, 0);
	glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_RENDERBUFFER, rt.Depth);
	glBindFramebuffer(GL_FRAMEBUFFER, 0);

	_CheckRenderTargets(rt);
}

_ResizeRenderTargets :: (rt: *RenderTargets, width: u32, height: u32, samples: u32)
{
	_AllocateRenderTargets(rt, width, height, samples);
	_CheckRenderTargets(rt);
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

_QueryMaxSamples :: () -> u32
{
	maxColor, maxRenderbuffer: s32;
	glGetIntegerv(GL_MAX_COLOR_TEXTURE_SAMPLES, *maxColor);
	glGetIntegerv(GL_MAX_SAMPLES, *maxRenderbuffer);
	return cast(u32) min(maxColor, maxRenderbuffer);
}

RenderTargets :: struct
{
	Framebuffer: u32;
	HdrColor: Texture;
	Depth: u32;
	Output: Texture;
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
