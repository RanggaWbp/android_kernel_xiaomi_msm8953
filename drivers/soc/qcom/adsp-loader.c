/*
 * Minimal in-tree ADSP loader for msm8953.
 *
 * Vendor init (init.qcom.rc) writes /sys/kernel/boot_adsp/boot 1 on
 * early-boot to load the LPASS/ADSP image. The vendor techpack module
 * adsp_loader_dlkm.ko is not shipped with this ROM, so provide the same
 * sysfs interface from vmlinux, without the APR dependency.
 *
 * SPDX-License-Identifier: GPL-2.0
 */

#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/init.h>
#include <linux/device.h>
#include <linux/kobject.h>
#include <linux/sysfs.h>
#include <linux/workqueue.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/platform_device.h>
#include <soc/qcom/subsystem_restart.h>

#define BOOT_CMD 1
#define IMAGE_UNLOAD_CMD 0
#define SSR_RESET_CMD 1

static struct kobject *boot_adsp_obj;
static void *adsp_pil;
static DEFINE_MUTEX(adsp_loader_mutex);

static void adsp_load_work_fn(struct work_struct *work)
{
	void *pil;

	mutex_lock(&adsp_loader_mutex);
	if (!adsp_pil) {
		pil = subsystem_get("adsp");
		if (IS_ERR(pil))
			pr_err("adsp-loader: subsystem_get(adsp) failed (%ld)\n",
			       PTR_ERR(pil));
		else
			adsp_pil = pil;
	}
	mutex_unlock(&adsp_loader_mutex);
}

static DECLARE_WORK(adsp_load_work, adsp_load_work_fn);

static ssize_t adsp_boot_store(struct kobject *kobj,
			       struct kobj_attribute *attr,
			       const char *buf, size_t count)
{
	int cmd;

	if (kstrtoint(buf, 10, &cmd))
		return -EINVAL;

	if (cmd == BOOT_CMD) {
		schedule_work(&adsp_load_work);
	} else if (cmd == IMAGE_UNLOAD_CMD) {
		mutex_lock(&adsp_loader_mutex);
		if (adsp_pil) {
			subsystem_put(adsp_pil);
			adsp_pil = NULL;
		}
		mutex_unlock(&adsp_loader_mutex);
	}
	return count;
}

static ssize_t adsp_ssr_store(struct kobject *kobj,
			      struct kobj_attribute *attr,
			      const char *buf, size_t count)
{
	int cmd;

	if (kstrtoint(buf, 10, &cmd))
		return -EINVAL;

	if (cmd == SSR_RESET_CMD)
		subsystem_restart("adsp");
	return count;
}

static struct kobj_attribute boot_attribute =
	__ATTR(boot, 0220, NULL, adsp_boot_store);
static struct kobj_attribute ssr_attribute =
	__ATTR(ssr, 0220, NULL, adsp_ssr_store);

static struct attribute *adsp_attrs[] = {
	&boot_attribute.attr,
	&ssr_attribute.attr,
	NULL,
};

static struct attribute_group adsp_attr_group = {
	.attrs = adsp_attrs,
};

static int adsp_loader_probe(struct platform_device *pdev)
{
	int ret;

	boot_adsp_obj = kobject_create_and_add("boot_adsp", kernel_kobj);
	if (!boot_adsp_obj)
		return -ENOMEM;

	ret = sysfs_create_group(boot_adsp_obj, &adsp_attr_group);
	if (ret) {
		kobject_del(boot_adsp_obj);
		boot_adsp_obj = NULL;
		return ret;
	}
	return 0;
}

static int adsp_loader_remove(struct platform_device *pdev)
{
	mutex_lock(&adsp_loader_mutex);
	if (adsp_pil) {
		subsystem_put(adsp_pil);
		adsp_pil = NULL;
	}
	mutex_unlock(&adsp_loader_mutex);
	cancel_work_sync(&adsp_load_work);

	if (boot_adsp_obj) {
		sysfs_remove_group(boot_adsp_obj, &adsp_attr_group);
		kobject_del(boot_adsp_obj);
		boot_adsp_obj = NULL;
	}
	return 0;
}

static const struct of_device_id adsp_loader_dt_match[] = {
	{ .compatible = "qcom,adsp-loader" },
	{ },
};
MODULE_DEVICE_TABLE(of, adsp_loader_dt_match);

static struct platform_driver adsp_loader_driver = {
	.probe = adsp_loader_probe,
	.remove = adsp_loader_remove,
	.driver = {
		.name = "adsp-loader",
		.of_match_table = adsp_loader_dt_match,
	},
};

module_platform_driver(adsp_loader_driver);
MODULE_LICENSE("GPL v2");
