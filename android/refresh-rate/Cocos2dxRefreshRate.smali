.class public final Lorg/cocos2dx/lib/Cocos2dxRefreshRate;
.super Ljava/lang/Object;
.source "Cocos2dxRefreshRate.java"


# static fields
.field private static final RATE_TOLERANCE_LIMIT:F = 144.5f

.field private static final TARGET_RATE:F = 144.0f

.field private static volatile sRequestedRate:F = 144.0f


# direct methods
.method private static chooseMode(Landroid/view/Display$Mode;[Landroid/view/Display$Mode;)Landroid/view/Display$Mode;
    .locals 10

    invoke-virtual {p0}, Landroid/view/Display$Mode;->getPhysicalWidth()I

    move-result v0

    invoke-virtual {p0}, Landroid/view/Display$Mode;->getPhysicalHeight()I

    move-result v1

    const/4 v2, 0x0

    const/4 v3, 0x0

    sget v4, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->RATE_TOLERANCE_LIMIT:F

    array-length v5, p1

    const/4 v6, 0x0

    :goto_0
    if-ge v6, v5, :cond_1

    aget-object v7, p1, v6

    invoke-virtual {v7}, Landroid/view/Display$Mode;->getPhysicalWidth()I

    move-result v8

    if-ne v8, v0, :cond_0

    invoke-virtual {v7}, Landroid/view/Display$Mode;->getPhysicalHeight()I

    move-result v8

    if-ne v8, v1, :cond_0

    invoke-virtual {v7}, Landroid/view/Display$Mode;->getRefreshRate()F

    move-result v8

    cmpg-float v9, v8, v3

    if-lez v9, :cond_0

    cmpl-float v9, v8, v4

    if-gtz v9, :cond_0

    move-object v2, v7

    move v3, v8

    :cond_0
    add-int/lit8 v6, v6, 0x1

    goto :goto_0

    :cond_1
    if-nez v2, :cond_2

    move-object v2, p0

    :cond_2
    return-object v2
.end method

.method private static legacyRate(Landroid/view/Display;)F
    .locals 7

    invoke-virtual {p0}, Landroid/view/Display;->getSupportedRefreshRates()[F

    move-result-object v0

    const/4 v1, 0x0

    sget v2, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->RATE_TOLERANCE_LIMIT:F

    array-length v3, v0

    const/4 v4, 0x0

    :goto_0
    if-ge v4, v3, :cond_1

    aget v5, v0, v4

    cmpg-float v6, v5, v1

    if-lez v6, :cond_0

    cmpl-float v6, v5, v2

    if-gtz v6, :cond_0

    move v1, v5

    :cond_0
    add-int/lit8 v4, v4, 0x1

    goto :goto_0

    :cond_1
    const/4 v2, 0x0

    cmpl-float v2, v1, v2

    if-gtz v2, :cond_2

    invoke-virtual {p0}, Landroid/view/Display;->getRefreshRate()F

    move-result v1

    :cond_2
    return v1
.end method

.method public static requestSurface(Landroid/view/SurfaceHolder;)V
    .locals 3

    sget v0, Landroid/os/Build$VERSION;->SDK_INT:I

    const/16 v1, 0x1e

    if-lt v0, v1, :cond_0

    :try_start_0
    invoke-interface {p0}, Landroid/view/SurfaceHolder;->getSurface()Landroid/view/Surface;

    move-result-object v0

    if-eqz v0, :cond_0

    invoke-virtual {v0}, Landroid/view/Surface;->isValid()Z

    move-result v1

    if-eqz v1, :cond_0

    sget v1, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->sRequestedRate:F

    const/4 v2, 0x0

    invoke-virtual {v0, v1, v2}, Landroid/view/Surface;->setFrameRate(FI)V
    :try_end_0
    .catch Ljava/lang/RuntimeException; {:try_start_0 .. :try_end_0} :catch_0

    :cond_0
    return-void

    :catch_0
    move-exception v0

    return-void
.end method

.method public static requestWindow(Landroid/app/Activity;)V
    .locals 9

    :try_start_0
    invoke-virtual {p0}, Landroid/app/Activity;->getWindow()Landroid/view/Window;

    move-result-object v0

    invoke-virtual {p0}, Landroid/app/Activity;->getWindowManager()Landroid/view/WindowManager;

    move-result-object v1

    invoke-interface {v1}, Landroid/view/WindowManager;->getDefaultDisplay()Landroid/view/Display;

    move-result-object v1

    if-eqz v1, :cond_3

    sget v2, Landroid/os/Build$VERSION;->SDK_INT:I

    const/4 v3, 0x0

    const/16 v4, 0x17

    if-lt v2, v4, :cond_0

    invoke-virtual {v1}, Landroid/view/Display;->getMode()Landroid/view/Display$Mode;

    move-result-object v4

    invoke-virtual {v1}, Landroid/view/Display;->getSupportedModes()[Landroid/view/Display$Mode;

    move-result-object v5

    invoke-static {v4, v5}, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->chooseMode(Landroid/view/Display$Mode;[Landroid/view/Display$Mode;)Landroid/view/Display$Mode;

    move-result-object v4

    invoke-virtual {v4}, Landroid/view/Display$Mode;->getModeId()I

    move-result v3

    invoke-virtual {v4}, Landroid/view/Display$Mode;->getRefreshRate()F

    move-result v5

    goto :goto_0

    :cond_0
    invoke-static {v1}, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->legacyRate(Landroid/view/Display;)F

    move-result v5

    :goto_0
    const/4 v6, 0x0

    cmpg-float v7, v5, v6

    if-lez v7, :cond_3

    sget v7, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->TARGET_RATE:F

    invoke-static {v5, v7}, Ljava/lang/Math;->min(FF)F

    move-result v7

    sput v7, Lorg/cocos2dx/lib/Cocos2dxRefreshRate;->sRequestedRate:F

    invoke-static {v7}, Lorg/cocos2dx/lib/Cocos2dxRenderer;->setDisplayRefreshRate(F)V

    invoke-virtual {v0}, Landroid/view/Window;->getAttributes()Landroid/view/WindowManager$LayoutParams;

    move-result-object v1

    const/16 v4, 0x17

    if-lt v2, v4, :cond_2

    const/16 v4, 0x22

    if-ge v2, v4, :cond_1

    if-eqz v3, :cond_2

    const/4 v5, 0x0

    goto :goto_1

    :cond_1
    const/4 v3, 0x0

    move v5, v7

    :goto_1
    iget v8, v1, Landroid/view/WindowManager$LayoutParams;->preferredDisplayModeId:I

    if-eq v8, v3, :cond_2

    iput v3, v1, Landroid/view/WindowManager$LayoutParams;->preferredDisplayModeId:I

    iput v5, v1, Landroid/view/WindowManager$LayoutParams;->preferredRefreshRate:F

    goto :goto_2

    :cond_2
    iget v8, v1, Landroid/view/WindowManager$LayoutParams;->preferredRefreshRate:F

    cmpl-float v8, v8, v5

    if-eqz v8, :cond_3

    iput v5, v1, Landroid/view/WindowManager$LayoutParams;->preferredRefreshRate:F

    :goto_2
    invoke-virtual {v0, v1}, Landroid/view/Window;->setAttributes(Landroid/view/WindowManager$LayoutParams;)V
    :try_end_0
    .catch Ljava/lang/RuntimeException; {:try_start_0 .. :try_end_0} :catch_0

    :cond_3
    return-void

    :catch_0
    move-exception v0

    return-void
.end method
